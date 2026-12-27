// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3673, #3840 — the Demo's answer to the customer statement snapshot the
// customer page reads: the same figures, from the Demo's own rows
// (customerStatementOfPage), one balance per currency. The Demo has no
// server, so it has no allocation detail.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../../../features/money/application/customer_statement_of_page.dart';
import '../../../../features/money/application/unassigned_money.dart';
import '../../../../features/money/domain/dunning.dart';
import '../../../../features/money/domain/invoice_queries.dart';
import '../../../../features/money/presentation/invoicing/receivables_adapter.dart';
import '../../../../features/money/providers/customer_statement_providers.dart';
import '../../../parties/joined_records.dart';
import '../../demo_fixture.dart';
import '../../demo_space_pick.dart';
import 'demo_payment_apply.dart' show demoAccountLeft, demoCreditUsedUp, demoKeptCredit;

class _DemoCustomerStatementReader implements CustomerStatementReader {
  const _DemoCustomerStatementReader({
    required this.invoices,
    required this.ledgerOf,
    required this.currencyOf,
    required this.keptOf,
    required this.joinedInto,
  });

  /// The records joined into another, each with the one it went into: a statement holds those of both.
  final Map<String, String> joinedInto;

  /// The records whose documents and payments the statement of [memberId] holds.
  Set<String> _recordsOf(String memberId) => JoinedRecords(joinedInto).recordsOf(memberId);

  final InvoiceQueries invoices;

  /// The workspace's ledger.
  final Future<List<LedgerEntry>> Function(String workspaceId) ledgerOf;

  /// The currency the workspace keeps its ledger in.
  final String Function(String workspaceId) currencyOf;

  /// What the payments of an invoice left as a credit on the account, of the
  /// credits made before an instant.
  final int Function(String invoiceId, bool Function(DateTime at) before) keptOf;

  @override
  Future<CustomerStatement> read(
    String workspaceId,
    String memberId,
    DateTime asOf,
  ) => _at(workspaceId, memberId, asOf, cutoff: null);

  /// #3839 — the open items at [cutoff] (null: everything the Demo holds):
  /// the documents issued, the payments recorded and the matches made
  /// before it.
  Future<CustomerStatement> _at(
    String workspaceId,
    String memberId,
    DateTime asOf, {
    required DateTime? cutoff,
  }) async {
    bool before(DateTime at) => cutoff == null || at.isBefore(cutoff);
    final all = [
      for (final i in await invoices.fetchInvoices(workspaceId))
        if (before(i.issuedAt)) i,
    ];
    final matches = {
      for (final e in (await invoices.fetchInvoiceMatches(workspaceId)).entries)
        if (before(e.value.matchedAt))
          e.key: switch (e.value.writeoffAt) {
            // a rest that is written off later was still owed
            final off? when !before(off) => e.value.copyWith(writeoffAt: null),
            _ => e.value,
          },
    };
    final receivables = ReceivablesReader(
      matches: matches,
      reminders: const {},
      rules: const DunningRules(),
      now: asOf,
      dayOf: (instant) => instant,
      joined: JoinedRecords(joinedInto),
    ).read(all);
    final unassigned = unassignedPaymentsByCustomer(
      ledger: [
        for (final e in await ledgerOf(workspaceId))
          if (before(e.createdAt)) e,
      ],
      use: paymentUseOf(
        junction: await invoices.fetchConsumedPaymentIds(workspaceId),
        moved: const {},
        // What waits for an approval is part of the balance, and a statement assigns nothing.
        waiting: const {},
      ),
      invoices: all,
      joined: JoinedRecords(joinedInto),
    );
    return customerStatementOfPage(
      customerId: memberId,
      asOf: asOf,
      receivables: receivables,
      unassigned: unassigned[memberId] ?? const [],
      ledgerCurrency: currencyOf(workspaceId),
      left: _left(all.where((i) => _recordsOf(memberId).contains(i.memberId)), matches, before),
    );
  }

  /// What the statement keeps of each of [documents], as the server does: an
  /// invoice what its payments did not cover, covered or not by its own credit
  /// notes, and a credit note what was neither paid back nor used up by an
  /// invoice whose rest is written off.
  Map<String, StatementLeft> _left(
    Iterable<Invoice> documents,
    Map<String, InvoiceMatch> matches,
    bool Function(DateTime at) before,
  ) {
    final unpaid = {
      for (final i in documents)
        if (!i.isVoided && !i.isFolded) i.id: demoAccountLeft(i, matches[i.id], kept: keptOf(i.id, before)),
    };
    int usedUp(Invoice i) => demoCreditUsedUp(
      i,
      documents: documents,
      match: matches[i.creditOfInvoiceId],
      openOf: (note) => -(unpaid[note.id] ?? 0),
    );
    final cents = {
      for (final i in documents)
        if (unpaid[i.id] case final left?) i.id: left + usedUp(i),
    };
    int creditOf(Invoice invoice) => documents
        .where((c) => c.creditOfInvoiceId == invoice.id && c.currency == invoice.currency && c.totalCents < 0)
        .fold(0, (sum, c) => sum - (cents[c.id] ?? 0));
    return {
      for (final i in documents)
        if (cents[i.id] case final left?) i.id: (cents: left, credited: left > 0 && left <= creditOf(i)),
    };
  }

  /// #3839 — the period as the server builds it: the open items at its
  /// start, again just after each instant at which a document, a payment or
  /// a match of the customer appeared, and at its end.
  @override
  Future<CustomerStatementPeriod> period(
    String workspaceId,
    String memberId,
    DateTime from,
    DateTime to,
  ) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day + 1);
    final theirs = [
      for (final i in await invoices.fetchInvoices(workspaceId))
        if (_recordsOf(memberId).contains(i.memberId)) i,
    ];
    final matches = await invoices.fetchInvoiceMatches(workspaceId);
    final instants = <DateTime>{
      for (final i in theirs) i.issuedAt,
      for (final m in matches.values)
        if (theirs.any((i) => i.id == m.invoiceId)) ...[m.matchedAt, ?m.writeoffAt],
      for (final e in await ledgerOf(workspaceId))
        if (_recordsOf(memberId).contains(e.memberId)) e.createdAt,
    }.where((t) => !t.isBefore(start) && t.isBefore(end)).toList()..sort();
    const micro = Duration(microseconds: 1);
    return statementPeriodOf(
      from: start,
      to: DateTime(to.year, to.month, to.day),
      opening: await _at(workspaceId, memberId, start, cutoff: start),
      steps: [
        for (final t in instants)
          (t, await _at(workspaceId, memberId, t, cutoff: t.add(micro))),
      ],
      closing: await _at(workspaceId, memberId, end, cutoff: end),
      history: StatementHistory(
        writeOffs: [
          for (final i in theirs)
            if (matches[i.id]?.writeoffAt case final at?)
              (
                at: at,
                currency: i.currency,
                invoiceId: i.id,
                creditNoteIds: {
                  for (final c in theirs)
                    if (c.creditOfInvoiceId == i.id && c.totalCents < 0) c.id,
                },
              ),
        ],
      ),
    );
  }
}

/// #3673 — the Demo's statement reader over one space's money: the page's own
/// rules, since the Demo has no server to ask.
CustomerStatementReader demoCustomerStatementReader(DemoSpaceParts space) =>
    _DemoCustomerStatementReader(
      invoices: space.money.invoiceQueries,
      joinedInto: space.workspaces.joinedInto,
      ledgerOf: space.money.accountQueries.fetchWorkspaceLedger,
      keptOf: (id, before) => demoKeptCredit(space.money, id, before: before),
      currencyOf: (id) =>
          space.workspaces.workspaces
              .where((w) => w.id == id)
              .firstOrNull
              ?.currencyCode ??
          '',
    );

/// #3846 — the statement of the space the scope is looking at, kept on that
/// space's stores.
Override demoCustomerStatementOverride(DemoFixture fixture) =>
    customerStatementReaderProvider.overrideWith(
      (ref) => fixture.stores.at(demoOpenSpace(ref)).statement,
    );
