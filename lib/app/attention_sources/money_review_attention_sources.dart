// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's work beyond the invoices on What needs you: the purchase documents
// waiting for my approval, the settlement reports kept for review, the
// supplier e-invoices received, the bank movements to match, the VAT returns
// not filed and the accounting connections that need signing in again. Each
// source reads the provider its own screen reads and counts what that screen
// shows as waiting. Built here, where the features are composed, so neither
// money nor the workspace imports the other for it.

import '../../features/money/domain/einvoice_inbox.dart';
import '../../features/money/providers/accounting_connection_providers.dart';
import '../../features/money/providers/bank_statement_providers.dart'
    show bankStatementsProvider;
import '../../features/money/providers/einvoice_arrival_providers.dart';
import '../../features/money/providers/einvoice_inbox_providers.dart';
import '../../features/money/providers/purchase_approval_provider.dart';
import '../../features/money/providers/settlement_review_providers.dart';
import '../../features/money/providers/vat_declaration_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The review sources, in the order lib/app registers them.
final moneyReviewAttentionSources = [
  _purchaseApprovalsAttention,
  _settlementReviewsAttention,
  _eInvoiceInboxAttention,
  _bankLinesAttention,
  _vatReturnsAttention,
  _accountingConnectionsAttention,
];

/// One line counting [count] things of [subject], or none when nothing waits.
List<Attention> _one(
  int count, {
  required AttentionKind kind,
  required String subject,
  required AttentionAction action,
  required String route,
  DateTime? since,
}) => [
  if (count > 0)
    Attention(
      kind: kind,
      subject: subject,
      action: action,
      count: count,
      route: route,
      waitingSince: since,
    ),
];

/// The purchase documents waiting for my decision, counted as the drawer's
/// badge counts them: the first page's total. The page names no day a
/// document began to wait, so the line prints no age. A bill waiting for
/// approval is a document, not an event, so no decision line says it too.
final _purchaseApprovalsAttention = AttentionSource(
  id: 'purchaseApprovals',
  feature: WorkspaceFeature.purchases,
  permissions: const {WorkspacePermission.approveExpenses},
  reads: [purchaseApprovalPageProvider],
  lines: (ref) async {
    final id = await currentWorkspaceId(ref);
    if (id == null) return const [];
    final page = await ref.watch(
      purchaseApprovalPageProvider((workspaceId: id, after: null)).future,
    );
    return _one(
      page.count,
      kind: AttentionKind.money,
      subject: 'purchaseApprovals',
      action: AttentionAction.approvePurchases,
      route: '/money/purchases/approvals',
    );
  },
);

/// The settlement reports a provider sent that were kept for review and that
/// nobody has handled yet, as the payment settings list them.
final _settlementReviewsAttention = AttentionSource(
  id: 'settlementReviews',
  feature: WorkspaceFeature.onlinePayments,
  permissions: const {WorkspacePermission.manageIntegrations},
  reads: [settlementReviewListProvider],
  lines: (ref) async {
    final id = await currentWorkspaceId(ref);
    if (id == null) return const [];
    final reviews = await ref.watch(settlementReviewListProvider(id).future);
    return _one(
      reviews.where((r) => !r.handled).length,
      kind: AttentionKind.money,
      subject: 'settlementReviews',
      action: AttentionAction.reviewSettlements,
      route: '/payment-config',
    );
  },
);

/// The supplier e-invoices received and not yet matched or rejected, as the
/// inbox of the e-invoicing settings shows them; for whoever may file them
/// also those that arrived and are not in it yet: waiting, or set aside. The screen sits behind
/// invoicing as well, so without it the line is not offered.
final _eInvoiceInboxAttention = AttentionSource(
  id: 'eInvoiceInbox',
  feature: WorkspaceFeature.einvoiceCustomerDelivery,
  permissions: const {WorkspacePermission.manageIntegrations},
  reads: [eInvoiceInboxProvider, eInvoiceDeliveriesProvider],
  lines: (ref) async {
    if (!ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.invoicing)) {
      return const [];
    }
    final id = await currentWorkspaceId(ref);
    if (id == null) return const [];
    final inbox = await ref.watch(eInvoiceInboxProvider(id).future);
    final arrived = ref.watch(mayFileArrivedEInvoicesProvider)
        ? await ref.watch(eInvoiceDeliveriesProvider(id).future)
        : const <EInvoiceDelivery>[];
    return _one(
      inbox.where((d) => d.status == InboxStatus.received).length +
          arrived.where((d) => d.state == DeliveryState.waiting || d.state == DeliveryState.setAside).length,
      kind: AttentionKind.money,
      subject: 'eInvoiceInbox',
      action: AttentionAction.reviewEInvoices,
      route: '/einvoice-config',
    );
  },
);

/// The bank movements still waiting for a person, summed over the statements
/// as the accounting status counts them. A statement names its period, not
/// when its movements began to wait, so the line prints no age.
final _bankLinesAttention = AttentionSource(
  id: 'bankLines',
  feature: WorkspaceFeature.bankImport,
  permissions: const {WorkspacePermission.viewFinances},
  reads: [bankStatementsProvider],
  lines: (ref) async {
    final id = await currentWorkspaceId(ref);
    if (id == null) return const [];
    final statements = await ref.watch(bankStatementsProvider(id).future);
    return _one(
      statements.fold(0, (sum, s) => sum + s.openCount),
      kind: AttentionKind.money,
      subject: 'bankLines',
      action: AttentionAction.matchBankLines,
      route: '/money/bank',
    );
  },
);

/// The VAT returns saved and not filed, the oldest first in age. Only the
/// owner prepares and files a return (the page shows its buttons to them
/// alone), so the line is the owner's; the page itself sits behind invoicing.
final _vatReturnsAttention = AttentionSource(
  id: 'vatReturns',
  feature: WorkspaceFeature.vatDeclarations,
  permissions: const {WorkspacePermission.viewFinances},
  reads: [vatDeclarationsProvider, myMemberProvider],
  lines: (ref) async {
    final features = ref.watch(enabledFeaturesSyncProvider);
    if (!features.contains(WorkspaceFeature.invoicing)) return const [];
    final me = await ref.watch(myMemberProvider.future);
    if (me == null || !me.isOwner) return const [];
    final open = [
      for (final d in await ref.watch(vatDeclarationsProvider.future))
        if (!d.isFiled) d,
    ];
    return _one(
      open.length,
      kind: AttentionKind.month,
      subject: 'vatReturns',
      action: AttentionAction.fileVatReturns,
      route: '/vat-declarations',
      since: oldestOf([for (final d in open) d.createdAt]),
    );
  },
);

/// The accounting connections that need a person before anything can be
/// delivered (signed out at the target, never finished, or refused), for
/// whoever may connect one; the accounting page sits behind the money tab.
final _accountingConnectionsAttention = AttentionSource(
  id: 'accountingConnections',
  feature: WorkspaceFeature.accountingConnectors,
  permissions: const {WorkspacePermission.manageBilling},
  reads: [accountingConnectionsProvider],
  lines: (ref) async {
    if (!ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.moneyTab)) {
      return const [];
    }
    final id = await currentWorkspaceId(ref);
    if (id == null) return const [];
    final connections = await ref.watch(
      accountingConnectionsProvider(id).future,
    );
    return _one(
      connections.where((c) => c.needsAttention).length,
      kind: AttentionKind.configuration,
      subject: 'accountingConnections',
      action: AttentionAction.reconnectAccounting,
      route: '/money/accounting',
    );
  },
);
