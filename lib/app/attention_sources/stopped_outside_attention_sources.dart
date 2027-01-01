// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you of the work that stopped halfway outside DesKilo: one source for each way out, for whoever may act on it, and one
// for the operator of the server. Built here, where the features are composed (attention_wiring.dart registers them).
import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/stopped_outside.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/instance_providers.dart';
import '../../features/workspace/providers/stopped_outside_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The sources of what stopped outside, in the order lib/app registers them.
final stoppedOutsideAttentionSources = [
  _stopped(
    StoppedSource.cardPayments,
    action: AttentionAction.answerCardPayment,
    features: const [WorkspaceFeature.counterReceipts],
    permissions: const {WorkspacePermission.issueInvoices},
    route: (_) => Routes.tillReceipts,
    kind: AttentionKind.moneyIn,
  ),
  _stopped(
    StoppedSource.tillSignatures,
    action: AttentionAction.checkSaleSignature,
    features: const [WorkspaceFeature.counterReceipts],
    permissions: const {WorkspacePermission.issueInvoices},
    // what the sweep left is swept again where a till session is closed; another one is signed when its sale goes on
    route: (row) => row.what == StoppedKind.left ? Routes.tillDrawer : Routes.tillReceipts,
    kind: AttentionKind.moneyIn,
  ),
  _stopped(
    StoppedSource.invoiceMails,
    action: AttentionAction.sayWhetherMailArrived,
    features: const [WorkspaceFeature.invoicing],
    permissions: const {WorkspacePermission.issueInvoices},
    route: (row) => Routes.invoice(row.target),
    kind: AttentionKind.moneyIn,
  ),
  _stopped(
    StoppedSource.orderMails,
    action: AttentionAction.sayWhetherMailArrived,
    features: const [WorkspaceFeature.purchaseOrders],
    permissions: const {WorkspacePermission.managePurchases},
    route: (row) => Routes.purchaseOrder(row.target),
    kind: AttentionKind.money,
  ),
  _stopped(
    StoppedSource.classNotices,
    action: AttentionAction.tellClassYourself,
    features: const [WorkspaceFeature.sessions, WorkspaceFeature.sessionNotices],
    permissions: const {WorkspacePermission.viewRoster},
    route: (row) => Routes.sessionRosterOf(row.target),
    kind: AttentionKind.person,
  ),
  _stopped(
    StoppedSource.accountingTransfers,
    action: AttentionAction.deliverToAccountingAgain,
    features: const [WorkspaceFeature.accountingConnectors, WorkspaceFeature.moneyTab],
    permissions: const {WorkspacePermission.manageBilling, WorkspacePermission.viewFinances},
    route: (_) => Routes.moneyAccounting,
    kind: AttentionKind.month,
  ),
  _stopped(
    StoppedSource.accountingUnclear,
    action: AttentionAction.deliverToAccountingAgain,
    features: const [WorkspaceFeature.accountingConnectors, WorkspaceFeature.moneyTab],
    permissions: const {WorkspacePermission.manageBilling, WorkspacePermission.viewFinances},
    route: (_) => Routes.moneyAccounting,
    kind: AttentionKind.month,
  ),
  _stopped(
    StoppedSource.passNotices,
    action: AttentionAction.tellClassYourself,
    features: const [WorkspaceFeature.sessions, WorkspaceFeature.sessionNotices, WorkspaceFeature.sessionPasses],
    permissions: const {WorkspacePermission.viewRoster},
    // the studio's customers, each with the passes they hold
    route: (_) => Routes.sessionCustomers,
    kind: AttentionKind.person,
  ),
  _stopped(
    StoppedSource.roomNotices,
    action: AttentionAction.tellClassYourself,
    features: const [WorkspaceFeature.sessions, WorkspaceFeature.sessionNotices],
    permissions: const {WorkspacePermission.viewRoster},
    // the roster shows the rooms held on its day; the page of the rooms themselves is for who plans the services
    route: (row) => Uri(path: Routes.sessionRoster, queryParameters: {if (row.target.isNotEmpty) 'day': row.target}).toString(),
    kind: AttentionKind.person,
  ),
  _refusedStatusesAttention,
];

/// The source [source], open with every one of [features] on: a line of [kind] for each row the server gives, opening [route].
/// What a customer pays or was billed is money that comes in, an order to a supplier money that leaves, and the documents of
/// the accounting are the paperwork of the month.
AttentionSource _stopped(
  StoppedSource source, {
  required AttentionAction action,
  required List<WorkspaceFeature> features,
  required Set<WorkspacePermission> permissions,
  required String Function(StoppedOutside row) route,
  required AttentionKind kind,
}) => AttentionSource(
  id: source.name,
  feature: features.first,
  permissions: permissions,
  reads: [stoppedOutsideProvider],
  lines: (ref) async {
    final on = ref.watch(enabledFeaturesSyncProvider);
    if (!features.every(on.contains)) return const [];
    final workspaceId = await currentWorkspaceId(ref);
    if (workspaceId == null || !ref.mounted) return const [];
    return [
      for (final row in await ref.watch(stoppedOutsideProvider((workspaceId: workspaceId, source: source)).future))
        Attention(
          kind: kind,
          subject: row.what.name,
          action: action,
          record: row.id.isEmpty ? null : row.id,
          waitingSince: row.since,
          count: row.count,
          number: row.label,
          owed: switch (row.minor) {
            final minor? => (minor: minor, currency: row.currency),
            null => null,
          },
          route: route(row),
        ),
    ];
  },
);

/// The servers that refused a status message or a membership for good, one line for each and its kind, for the operator of the server alone.
final _refusedStatusesAttention = AttentionSource(
  id: 'refusedStatuses',
  reads: [instanceResponsiblesProvider, refusedStatusesProvider],
  lines: (ref) async {
    if ((await ref.watch(instanceResponsiblesProvider.future)).you == null || !ref.mounted) return const [];
    return [
      for (final server in await ref.watch(refusedStatusesProvider.future))
        Attention(
          kind: AttentionKind.instance,
          subject: server.subject,
          action: AttentionAction.askServerOperator,
          record: server.id,
          waitingSince: server.since,
          count: server.count,
          business: server.server,
          route: Routes.installationBusinesses,
        ),
    ];
  },
);
