// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's part of What needs you: the invoicing "To do", the payments a
// provider reversed that nobody has looked at, and the class places nobody
// paid for yet. Each reads what its own screen
// reads. Built here, where the features are composed, so that
// neither money nor the workspace imports the other for it
// (attention_wiring.dart registers them).
import '../../core/navigation/routes.dart';
import '../../core/time/clock.dart';
import '../../features/money/providers/payment_reversals_provider.dart';
import '../../features/sessions/providers/open_places_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/waiting_figures.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/figured_attention_source.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'invoicing_todo_attention_source.dart';
import 'rentals_to_invoice_attention_source.dart';

/// Money's sources, in the order lib/app registers them.
final moneyAttentionSources = [
  invoicingTodoAttention,
  rentalsToInvoiceAttention,
  _reversalsAttention,
  _openClassPlacesAttention,
];

/// #3925 — ONE line for the payments a provider reversed that wait to be
/// looked at, for whoever reads the payments screen it opens: the books may
/// still need correcting. None when nothing waits.
final _reversalsAttention = figuredAttentionSource(
  id: 'reversals',
  features: const [WorkspaceFeature.moneyTab],
  permissions: const {WorkspacePermission.viewFinances},
  reads: [paymentReversalsProvider],
  single: (ref, workspaceId) async {
    final reversed = await ref.watch(paymentReversalsProvider(workspaceId).future);
    return WaitingFigure(count: reversed.length, since: oldestOf([for (final p in reversed) p.reversedAt]));
  },
  lines: (_) => (figure) => [
    if (figure.count > 0)
      Attention(
        kind: AttentionKind.money,
        subject: 'reversals',
        action: AttentionAction.reviewReversals,
        waitingSince: figure.since,
        count: figure.count,
        route: '/money/payments',
      ),
  ],
);

/// The class places nobody paid for, for whoever bills: how many and what they
/// owe together, one line for each currency. It opens the roster of the class
/// that waits longest, where the desk settles its places, so it needs the right
/// to open that roster too. The server counts what the rosters show as open,
/// past days included. None when every place is paid.
final _openClassPlacesAttention = AttentionSource(
  id: 'openClassPlaces',
  feature: WorkspaceFeature.sessions,
  permissions: const {
    WorkspacePermission.manageBilling,
    WorkspacePermission.viewRoster,
  },
  reads: [openPlacesProvider],
  lines: (ref) async {
    final clock = ref.watch(clockProvider);
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null || !ref.mounted) return const [];
    final open = await ref.watch(openPlacesProvider(workspace.id).future);
    return [
      for (final places in open)
        if (places.places > 0)
          Attention(
            kind: AttentionKind.money,
            subject: 'openClassPlaces',
            // the currency tells two lines of one source apart
            record: places.currency,
            action: AttentionAction.settleClassPlaces,
            // a place in a class still to come waits for nothing yet
            waitingSince: places.oldestStartsAt.isAfter(clock.now())
                ? null
                : places.oldestStartsAt,
            count: places.places,
            owed: (minor: places.openMinor, currency: places.currency),
            route: Routes.sessionRosterOf(places.oldestSessionId),
          ),
    ];
  },
);
