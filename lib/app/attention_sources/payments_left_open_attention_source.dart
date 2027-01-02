// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments that were recorded and left their invoice open, on What needs you: declared and approved, or paid online,
// where nobody was there to be told.
import '../../core/navigation/routes.dart';
import '../../features/money/providers/payments_left_open_provider.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// A line for each of them, for whoever may match payments: it says which invoice and why, and opens the invoice, whose page
/// names the payment. A line goes with its invoice, once that is matched or waits for nothing.
final paymentsLeftOpenAttention = AttentionSource(
  id: 'paymentsLeftOpen',
  feature: WorkspaceFeature.invoicing,
  permissions: const {WorkspacePermission.issueInvoices},
  reads: [paymentsLeftOpenProvider],
  lines: (ref) async {
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null || !ref.mounted) return const [];
    return [
      for (final left in await ref.watch(paymentsLeftOpenProvider(workspace.id).future))
        Attention(
          kind: AttentionKind.moneyIn,
          subject: left.reason.name,
          action: AttentionAction.matchLeftOpen,
          record: left.key,
          number: left.number,
          waitingSince: left.paidOn,
          route: Routes.invoice(left.invoiceId),
        ),
    ];
  },
);
