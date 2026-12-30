// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math';

import 'package:deskilo/features/money/domain/member_account.dart';
import 'package:deskilo/features/money/domain/member_account_queries.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/domain/usage_record.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../demo_money.dart';
import 'demo_member_statement.dart';
import 'demo_payment_apply.dart' show demoAccountLeft, demoKeptCredit;

/// #2591 — a member's account, statement, ledger and usage reads, in the demo:
/// answered from one space's in-memory money store ([DemoMoney]);
/// every other port of that space reads and writes the same store.
class DemoMemberAccountQueries implements MemberAccountQueries {
  DemoMemberAccountQueries(this._m);

  final DemoMoney _m;

  /// #3305 — set by the Demo: the statement is then each member's own, as the
  /// server computes it; unset, a test's canned [DemoMoney.statement].
  DemoStatementSource? statementSource;

  @override
  Future<Statement> fetchStatement(String memberId, String period) async {
    _m.fetchedPeriods.add(period);
    if (statementSource case final source?) {
      // As member_statement: a member reads their own statement; another
      // member's needs the space's admin or owner.
      final caller = source.caller();
      if (caller == null ||
          (caller.id != memberId && !caller.isAdmin && !caller.isOwner)) {
        throw StateError('not your statement');
      }
      return demoMemberStatement(_m, source, memberId, period);
    }
    // #512 — months fully before the membership owe NOTHING.
    if (_m.memberJoinedPeriod != null &&
        period.compareTo(_m.memberJoinedPeriod!) < 0) {
      return Statement(
        period: period,
        subscriptionPct: _m.statement.subscriptionPct,
        feeCents: 0,
        includedHalfDays: 0,
        openDays: 0,
        usedHalfDays: 0,
        extraHalfDays: 0,
        overageCents: 0,
        creditsCents: 0,
        balanceCents: 0,
        overagePolicy: _m.statement.overagePolicy,
      );
    }
    return _m.statements[period] ?? _m.statement.copyWith(period: period);
  }

  @override
  Future<MemberAccount> fetchMemberAccount(String memberId) async {
    if (_m.accountFailure != null) throw _m.accountFailure!;
    // Mirrors the member_account RPC over the fake stores.
    bool baked(LedgerEntry e) => _m.invoices.any(
      (i) =>
          i.memberId == memberId &&
          !i.isVoided &&
          i.period == e.period &&
          i.issuedAt.isAfter(e.createdAt),
    );
    // Spare credit only: an avoir of any month, or a payment left over
    // from a PAST month — running-month payments offset the upcoming
    // invoice and stay ordinary payments.
    // #3292 — the space's own day (the Demo's clock), not the tests' fixed one.
    final today = _m.clock();
    final nowPeriod = yearMonth(today.year, today.month);
    final credit = _m.ledger
        .where(
          (e) =>
              e.memberId == memberId &&
              e.kind == LedgerKind.credit &&
              (e.category == LedgerCategory.adjustment ||
                  (e.category == LedgerCategory.payment &&
                      e.period.compareTo(nowPeriod) < 0)) &&
              !baked(e),
        )
        // #3671 — what is left of a credit, not its whole amount.
        .fold(0, (sum, e) => sum + _m.remainingOf(e));
    final replaced = {for (final i in _m.invoices) ?i.replacesInvoiceId};
    final open = <OpenInvoicePosition>[];
    for (final invoice in _m.invoices) {
      if (invoice.memberId != memberId ||
          invoice.isVoided ||
          // owed with the collective invoice it was taken into, and nowhere else
          invoice.settledByInvoiceId != null ||
          invoice.totalCents <= 0 ||
          replaced.contains(invoice.id)) {
        continue;
      }
      final match = _m.invoiceMatchesStore[invoice.id];
      final left = demoAccountLeft(invoice, match, kept: demoKeptCredit(_m, invoice.id));
      if (left == 0) continue;
      open.add((
        invoiceId: invoice.id,
        number: invoice.number,
        period: invoice.period ?? '',
        totalCents: invoice.totalCents,
        paidCents: match?.paidCents ?? 0,
        remainingCents: left,
      ));
    }
    final openTotal = open.fold(0, (sum, o) => sum + o.remainingCents);
    final refunds = _m.invoices
        .where(
          (i) =>
              i.memberId == memberId &&
              !i.isVoided &&
              // in a collective invoice it was taken off what is paid there
              i.settledByInvoiceId == null &&
              i.totalCents < 0,
        )
        // A payout that awaits its approval counts as paid back, as on the server.
        .fold(0, (sum, i) {
          final paidBack = _m.invoiceMatchesStore[i.id]?.paidCents.abs() ?? 0;
          return sum + max(0, -i.totalCents - paidBack);
        });
    return MemberAccount(
      creditCents: credit,
      openInvoices: open,
      openTotalCents: openTotal,
      refundsDueCents: refunds,
      netPositionCents: credit + refunds - openTotal,
    );
  }

  @override
  Future<List<LedgerEntry>> fetchLedger(String memberId, {Set<String> joined = const {}}) async => [
    // #3292 — one member's entries, as the server's `member_id` filter reads.
    for (final e in _m.ledger)
      if (e.memberId == memberId || joined.contains(e.memberId)) e,
    ...demoRentalLedger(_m, memberId),
  ];

  @override
  Future<List<LedgerEntry>> fetchWorkspaceLedger(String workspaceId) async =>
      List.of(_m.ledger);
  Future<List<UsageRecord>> _usageRecords({
    required String workspaceId,
    required String period,
    String? memberId,
  }) async => [
    for (final record in _m.usageRecords)
      if (record.period == period &&
          (memberId == null || record.memberId == memberId))
        record,
  ];

  @override
  Future<UsageRead> readUsageRecords({
    required String workspaceId,
    required String period,
    String? memberId,
  }) async => UsageRead(
    records: await _usageRecords(
      workspaceId: workspaceId,
      period: period,
      memberId: memberId,
    ),
  );

  @override
  Future<bool> hasRecordedMoney(String workspaceId) async =>
      _m.invoices.isNotEmpty || _m.ledger.isNotEmpty;
}
