// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/traced.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import 'billing_run_overview_providers.dart';
import 'money_providers.dart';

part 'billing_invoice_sweep.g.dart';

/// Whether the business charges its members fees by invoice, so that its
/// papers speak of members and memberships.
@riverpod
bool membershipFeesInvoiced(Ref ref) =>
    ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.subscriptionInvoices);

/// Starts the run of [workspaceId] once more by hand and waits for its answer.
Future<int> startBillingRunAgain(WidgetRef ref, String workspaceId) {
  ref.invalidate(billingInvoiceSweepProvider(workspaceId));
  return ref.read(billingInvoiceSweepProvider(workspaceId).future);
}

/// #816 — the client-side clock for the billing cycle (#802): the first
/// issuer who opens Finances in a session runs `sweep_billing_invoices`
/// for the workspace, exactly as the reminder sweep runs (#726). The
/// sweep is idempotent (one invoice per member and month), so it costs
/// nothing when the cron already ran — and a workspace without pg_cron
/// still gets its subscription and usage invoices.
@Riverpod(keepAlive: true)
Future<int> billingInvoiceSweep(Ref ref, String workspaceId) async {
  final features = ref.read(enabledFeaturesSyncProvider);
  final community = features.contains(WorkspaceFeature.invoicing) &&
      (features.contains(WorkspaceFeature.subscriptionInvoices) || features.contains(WorkspaceFeature.usageInvoices));
  // #3633 — the studio's monthly subscriptions, billed by their own run beside the community's
  final studio = features.contains(WorkspaceFeature.sessionPasses);
  if (!community && !studio) return 0;
  final me = ref.read(myMemberProvider).value;
  if (me == null || !(me.isAdmin || me.isOwner)) return 0;
  final repository = ref.read(billingRulesRepositoryProvider);
  try {
    return await traced('money', 'sweep billing invoices', () async {
      final raised = community ? await repository.sweepBillingInvoices(workspaceId) : 0;
      return raised + (studio ? await repository.sweepSessionSubscriptions(workspaceId) : 0);
    }, source: billingInvoiceSweepProvider.name);
  } finally {
    // a run that failed half way has written down what it could not make too
    ref.invalidate(billingRunOverviewProvider);
  }
}
