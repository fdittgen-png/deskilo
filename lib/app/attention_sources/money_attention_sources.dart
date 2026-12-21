// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's part of What needs you: the month's members to invoice, and the
// payments a provider reversed that nobody has looked at. Each reads what its
// own screen reads. Built here, where the features are composed, so that
// neither money nor the workspace imports the other for it
// (attention_wiring.dart registers them).
import '../../features/money/application/payment_reversals.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// Money's sources, in the order lib/app registers them.
final moneyAttentionSources = [_invoicingAttention, _reversalsAttention];

/// The month's members with billable data and no invoice yet. ONE line for
/// the decision, not one per member: *issue for 7 members*. #4226 — only for
/// whoever may issue invoices, who reads the whole register (0131), so
/// everyone who sees the line reads the same number; it opens the invoices
/// screen, or the wizard where that feature is on, never a redirect. A month
/// to invoice has no age of its own, so the line prints none.
final _invoicingAttention = AttentionSource(
  id: 'invoicing',
  feature: WorkspaceFeature.invoicing,
  permissions: const {WorkspacePermission.issueInvoices},
  reads: [invoicingOverviewProvider],
  lines: (ref) async {
    final wizard = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.invoicingWizard);
    final overview = await ref.watch(invoicingOverviewProvider.future);
    if (overview.toInvoice.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.month,
        subject: 'invoicing',
        action: AttentionAction.issue,
        count: overview.toInvoice.length,
        route: wizard ? '/invoicing/wizard' : '/invoices',
      ),
    ];
  },
);

/// #3925 — ONE line for the payments a provider reversed that wait to be
/// looked at, for whoever reads the payments screen it opens: the books may
/// still need correcting. None when nothing waits.
final _reversalsAttention = AttentionSource(
  id: 'reversals',
  feature: WorkspaceFeature.moneyTab,
  permissions: const {WorkspacePermission.viewFinances},
  reads: [currentWorkspaceProvider],
  lines: (ref) async {
    final payments = ref.watch(paymentGatewayRepositoryProvider);
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null) return const [];
    final reversed = await reversalsAwaitingReviewIn(payments, workspace.id);
    if (reversed.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.money,
        subject: 'reversals',
        action: AttentionAction.reviewReversals,
        waitingSince: oldestOf([for (final p in reversed) p.reversedAt]),
        count: reversed.length,
        route: '/money/payments',
      ),
    ];
  },
);
