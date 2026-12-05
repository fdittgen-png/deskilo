// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/codes/dk_code.dart';
import 'billing_rules.dart';
import 'workspace_status.dart';

/// #2591 — when the automatic invoice runs happen, the remembered
/// repartition rule, and the workspace status the repartition wizard reads.
abstract interface class BillingRulesRepository {
  /// #802 — when the two automatic invoice runs happen.
  Future<BillingRules> fetchBillingRules(String workspaceId);

  /// #934 — the workspace's status over [from]..[to] (YYYY-MM), admins
  /// and owners only (RPC `workspace_status`).
  Future<WorkspaceStatus> fetchWorkspaceStatus(
    String workspaceId,
    String from,
    String to,
  );

  /// #934 — the remembered repartition rule (`billing_rules.repartition`).
  Future<RepartitionRule> fetchRepartitionRule(String workspaceId);

  /// #934 — remember the rule the wizard was adjusted to.
  Future<void> setRepartitionRule(String workspaceId, RepartitionRule rule);

  /// Owner/admin only, server-enforced. #4674 — saved over [read], the rules the form opened with: rules someone
  /// changed meanwhile throw [BillingRulesConflict] and nothing is written.
  Future<void> setBillingRules(String workspaceId, BillingRules rules, {required BillingRules read});

  /// Runs both invoice runs for this workspace NOW instead of waiting for
  /// the nightly clock, and answers how many documents it raised.
  Future<int> sweepBillingInvoices(String workspaceId);

  /// #3633 — bills the studio's monthly subscriptions that are due (the month each is in, the coming one in the advance
  /// window), apart from the community's runs; answers how many months it billed.
  Future<int> sweepSessionSubscriptions(String workspaceId);
}

/// #4674 — the billing rules changed on the server since the form read them; nothing was saved.
class BillingRulesConflict implements Exception {
  const BillingRulesConflict();

  /// The SQLSTATE `set_billing_rules_v2` raises.
  static const String sqlState = DkCode.dk409;

  @override
  String toString() => 'BillingRulesConflict: the billing rules changed since they were read';
}
