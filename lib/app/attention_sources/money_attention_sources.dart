// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's part of What needs you: the invoicing "To do", and the payments a
// provider reversed that nobody has looked at. Each reads what its own screen
// reads. Built here, where the features are composed, so that
// neither money nor the workspace imports the other for it
// (attention_wiring.dart registers them).
import '../../features/money/application/payment_reversals.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'invoicing_todo_attention_source.dart';

/// Money's sources, in the order lib/app registers them.
final moneyAttentionSources = [
  invoicingTodoAttention,
  _reversalsAttention,
];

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
