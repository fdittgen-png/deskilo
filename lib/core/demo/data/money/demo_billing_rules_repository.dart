// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/workspace_status_computation.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/billing_rules_repository.dart';
import 'package:deskilo/features/money/domain/billing_run_overview.dart';
import 'package:deskilo/features/money/domain/workspace_status.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../demo_money.dart';

/// #2591 — the demo's billing rules, the repartition rule and the workspace
/// status, answered from one space's in-memory money store
/// ([DemoMoney]); every other port of that space reads and writes the
/// same store.
class DemoBillingRules implements BillingRulesRepository {
  DemoBillingRules(this._m);

  final DemoMoney _m;

  @override
  Future<BillingRules> fetchBillingRules(String workspaceId) async =>
      _m.billingRules;

  @override
  Future<WorkspaceStatus> fetchWorkspaceStatus(
    String workspaceId,
    String from,
    String to,
  ) async => _m.status ?? demoWorkspaceStatus(_m, from, to);

  @override
  Future<RepartitionRule> fetchRepartitionRule(String workspaceId) async =>
      _m.repartitionRule;

  @override
  Future<void> setRepartitionRule(
    String workspaceId,
    RepartitionRule rule,
  ) async {
    _m.repartitionRule = rule;
  }

  @override
  Future<void> setBillingRules(String workspaceId, BillingRules rules, {required BillingRules read}) async {
    // #4674 — as the server: rules changed since they were read are refused, a repeat of the same save is no change.
    if (_m.billingRules == rules) return;
    if (_m.billingRules != read) {
      throw const PostgrestException(message: 'the billing rules changed since they were read', code: DkCode.dk409);
    }
    _m.billingRules = rules;
  }

  @override
  Future<int> sweepBillingInvoices(String workspaceId) async {
    _m.billingSweeps.add(workspaceId);
    return 0;
  }

  /// #3633 — the Demo's studio holds no monthly subscription yet (its use case comes with the products editor).
  @override
  Future<int> sweepSessionSubscriptions(String workspaceId) async => 0;

  /// The store's overview without the rows whose invoice is there now, as the server leaves them out.
  @override
  Future<BillingRunOverview> fetchRunOverview(String workspaceId) async {
    final kept = _m.runOverview;
    return BillingRunOverview(
      lastRun: kept.lastRun,
      notIssued: [for (final r in kept.notIssued) if (!_issued(r)) r],
      expenses: kept.expenses,
      failedRuns: kept.failedRuns,
    );
  }

  /// Whether the month of [row] has its invoice: of any state for a subscription, one still valid for the use.
  bool _issued(NotIssued row) => _m.invoices.any(
    (i) =>
        i.memberId == row.memberId &&
        i.period == row.period &&
        switch (row.kind) {
          NotIssuedKind.subscription => i.kind == InvoiceKind.subscription || i.kind == InvoiceKind.full,
          NotIssuedKind.usage => !i.isVoided && (i.kind == InvoiceKind.usage || i.kind == InvoiceKind.full),
          _ => false,
        },
  );
}
