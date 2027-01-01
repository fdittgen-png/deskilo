// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's work beyond the invoices on What needs you: the purchase documents
// waiting for my approval, the settlement reports kept for review, the
// supplier e-invoices received, the bank movements to match, the VAT returns
// not filed and the accounting connections that need signing in again. Each
// source reads the provider its own screen reads and counts what that screen
// shows as waiting. Built here, where the features are composed, so neither
// money nor the workspace imports the other for it.

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceLineGoodsFreeOfVat;

import '../../core/navigation/routes.dart';
import '../../features/money/domain/bank/bank_records.dart' show BankStatementsToDo;
import '../../features/money/domain/counterpart.dart' show CounterpartSide;
import '../../features/money/domain/einvoice_inbox.dart';
import '../../features/money/providers/accounting_connection_providers.dart';
import '../../features/money/providers/bank_statement_providers.dart'
    show bankStatementsProvider;
import '../../features/money/providers/einvoice_arrival_providers.dart';
import '../../features/money/providers/einvoice_inbox_providers.dart';
import '../../features/money/providers/goods_proof_providers.dart';
import '../../features/money/providers/link_limit_notice_providers.dart';
import '../../features/money/providers/money_providers.dart' show invoicesProvider;
import '../../features/money/providers/purchase_approval_provider.dart';
import '../../features/money/providers/settlement_review_providers.dart';
import '../../features/money/providers/vat_declaration_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/waiting_figures.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart' show AttentionSource;
import '../../features/workspace/providers/figured_attention_source.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The review sources, in the order lib/app registers them.
final moneyReviewAttentionSources = [
  _purchaseApprovalsAttention,
  _settlementReviewsAttention,
  _linkedInvoicesAttention,
  _eInvoiceInboxAttention,
  _bankLinesAttention,
  _vatReturnsAttention,
  _accountingConnectionsAttention,
  _goodsProofsAttention,
  _supplierLinkLimitsAttention,
  _customerLinkLimitsAttention,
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
final _purchaseApprovalsAttention = figuredAttentionSource(
  id: 'purchaseApprovals',
  features: const [WorkspaceFeature.purchases],
  permissions: const {WorkspacePermission.approveExpenses},
  reads: [purchaseApprovalPageProvider],
  single: (ref, workspaceId) async => WaitingFigure(
    count: (await ref.watch(purchaseApprovalPageProvider((workspaceId: workspaceId, after: null)).future)).count,
  ),
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.money,
    subject: 'purchaseApprovals',
    action: AttentionAction.approvePurchases,
    route: '/money/purchases/approvals',
  ),
);

/// The settlement reports a provider sent that were kept for review and that
/// nobody has handled yet, as the payment settings list them.
final _settlementReviewsAttention = figuredAttentionSource(
  id: 'settlementReviews',
  features: const [WorkspaceFeature.onlinePayments],
  permissions: const {WorkspacePermission.manageIntegrations},
  reads: [settlementReviewListProvider],
  // The list is read up to 100 reports: above that the server's figure is the right one.
  single: (ref, workspaceId) async {
    final reviews = await ref.watch(settlementReviewListProvider(workspaceId).future);
    return WaitingFigure(count: reviews.where((r) => !r.handled).length);
  },
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.moneyIn,
    subject: 'settlementReviews',
    action: AttentionAction.reviewSettlements,
    route: '/payment-config',
  ),
);

/// The invoices linked businesses sent that nobody took over: the one by its name, several by their number. An entry in a draft
/// or in a purchase that waits for its decision is not among them. It needs the purchases, and nothing of the e-invoicing.
final _linkedInvoicesAttention = figuredAttentionSource(
  id: 'linkedInvoices',
  features: const [WorkspaceFeature.purchases],
  permissions: const {WorkspacePermission.approveExpenses, WorkspacePermission.viewFinances},
  reads: [waitingLinkedInvoicesProvider],
  // The inbox is read up to 100 entries: above that the server's figure is the right one.
  single: (ref, workspaceId) async {
    final waiting = await ref.watch(waitingLinkedInvoicesProvider(workspaceId).future);
    return WaitingFigure(
      count: waiting.length,
      document: switch (waiting) {
        [final only] => (
          id: only.id,
          number: only.number,
          sender: only.supplierName,
          grossMinor: only.grossCents,
          currency: only.currency,
          dueOn: only.dueDate,
          type: only.documentType,
        ),
        _ => null,
      },
    );
  },
  lines: (_) => (figure) => switch (figure.document) {
    null => _one(
      figure.count,
      kind: AttentionKind.money,
      subject: 'linkedInvoices',
      action: AttentionAction.takeOverInvoices,
      route: Routes.moneyPurchases,
    ),
    final only => [
      Attention(
        kind: AttentionKind.money,
        subject: 'linkedInvoices',
        action: AttentionAction.takeOverInvoices,
        route: Routes.deliveredInvoice(only.id),
        document: (
          number: only.number,
          sender: only.sender,
          total: (minor: only.grossMinor, currency: only.currency),
          dueOn: DateTime.tryParse(only.dueOn ?? ''),
          isCredit: isCreditNoteType(only.type),
        ),
      ),
    ],
  },
);

/// The supplier e-invoices received and not yet matched or rejected, and those that arrived and are not in the inbox yet:
/// waiting, or set aside. Counted for whoever can act on them, who approves expenses and sees the finances. The page
/// sits behind invoicing as well, so without it the line is not offered.
final _eInvoiceInboxAttention = figuredAttentionSource(
  id: 'eInvoiceInbox',
  features: const [WorkspaceFeature.einvoiceCustomerDelivery, WorkspaceFeature.invoicing],
  permissions: const {WorkspacePermission.approveExpenses, WorkspacePermission.viewFinances},
  reads: [eInvoiceInboxProvider, eInvoiceDeliveriesProvider, waitingLinkedInvoicesProvider],
  // The inbox is read up to 100 entries: above that the server's figure is the right one.
  single: (ref, workspaceId) async {
    final inbox = await ref.watch(eInvoiceInboxProvider(workspaceId).future);
    final arrived = await ref.watch(eInvoiceDeliveriesProvider(workspaceId).future);
    // one that a linked business sent too is said by its own line
    final said = {for (final d in await ref.watch(waitingLinkedInvoicesProvider(workspaceId).future)) d.id};
    return WaitingFigure(
      count:
          inbox.where((d) => d.isFile && d.status == InboxStatus.received && !said.contains(d.id)).length +
          arrived.where((d) => d.state == DeliveryState.waiting || d.state == DeliveryState.setAside).length,
    );
  },
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.money,
    subject: 'eInvoiceInbox',
    action: AttentionAction.reviewEInvoices,
    route: '/einvoice-config',
  ),
);

/// The bank movements still waiting for a person, summed over the statements
/// as the accounting status counts them. A statement names its period, not
/// when its movements began to wait, so the line prints no age.
final _bankLinesAttention = figuredAttentionSource(
  id: 'bankLines',
  features: const [WorkspaceFeature.bankImport],
  permissions: const {WorkspacePermission.viewFinances},
  reads: [bankStatementsProvider],
  single: (ref, workspaceId) async =>
      WaitingFigure(count: (await ref.watch(bankStatementsProvider(workspaceId).future)).toDoCount),
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.moneyIn,
    subject: 'bankLines',
    action: AttentionAction.matchBankLines,
    route: Routes.moneyBankToMatch,
  ),
);

/// The VAT returns saved and not filed, the oldest first in age. Only the
/// owner prepares and files a return (the page shows its buttons to them
/// alone), so the line is the owner's; the page itself sits behind invoicing.
final _vatReturnsAttention = figuredAttentionSource(
  id: 'vatReturns',
  features: const [WorkspaceFeature.vatDeclarations, WorkspaceFeature.invoicing],
  permissions: const {WorkspacePermission.viewFinances},
  reads: [vatDeclarationsProvider, myMemberProvider],
  single: (ref, workspaceId) async {
    final me = await ref.watch(myMemberProvider.future);
    if (me == null || !me.isOwner) return WaitingFigure.none;
    final open = [
      for (final d in await ref.watch(vatDeclarationsProvider.future))
        if (!d.isFiled) d,
    ];
    return WaitingFigure(count: open.length, since: oldestOf([for (final d in open) d.createdAt]));
  },
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.month,
    subject: 'vatReturns',
    action: AttentionAction.fileVatReturns,
    route: '/vat-declarations',
    since: figure.since,
  ),
);

/// The accounting connections that need a person before anything can be
/// delivered (signed out at the target, never finished, or refused), for
/// whoever may connect one; the accounting page sits behind the money tab.
final _accountingConnectionsAttention = figuredAttentionSource(
  id: 'accountingConnections',
  features: const [WorkspaceFeature.accountingConnectors, WorkspaceFeature.moneyTab],
  permissions: const {WorkspacePermission.manageBilling},
  reads: [accountingConnectionsProvider],
  single: (ref, workspaceId) async {
    final connections = await ref.watch(accountingConnectionsProvider(workspaceId).future);
    return WaitingFigure(count: connections.where((c) => c.needsAttention).length);
  },
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.configuration,
    subject: 'accountingConnections',
    action: AttentionAction.reconnectAccounting,
    route: '/money/accounting',
  ),
);

/// The invoices for goods without VAT whose transport papers are not complete, for whoever issues invoices; the line opens the
/// page that lists them. It is one more line of the invoicing work, worded by its subject.
final _goodsProofsAttention = figuredAttentionSource(
  id: 'goodsProofs',
  features: const [WorkspaceFeature.invoicing],
  permissions: const {WorkspacePermission.issueInvoices},
  reads: [invoicesProvider, goodsProofsMissingProvider],
  // Where the server gives no figure, the list is asked for only when an invoice read anyway holds such goods: a business
  // without them makes no request more.
  single: (ref, workspaceId) async {
    final invoices = await ref.watch(invoicesProvider.future);
    final free = invoices.any((i) => i.lines.any((l) => l.goodsFreeOfVat != null));
    if (!free || !ref.mounted) return WaitingFigure.none;
    return WaitingFigure(count: (await ref.watch(goodsProofsMissingProvider(workspaceId).future)).length);
  },
  lines: (_) => (figure) => _one(
    figure.count,
    kind: AttentionKind.month,
    subject: 'goodsProofs',
    action: AttentionAction.invoicingTodo,
    route: Routes.goodsProofsWaiting,
  ),
);

/// The links of suppliers whose changes ask since the limit came, for whoever purchases; each line opens the supplier.
final _supplierLinkLimitsAttention = _linkLimits(
  id: 'supplierLinkLimits',
  side: CounterpartSide.buyer,
  permission: WorkspacePermission.managePurchases,
  route: (supplier) => '${Routes.moneySuppliers}/${Uri.encodeComponent(supplier)}',
);

/// The same for the links of customers, for whoever issues invoices; each line opens the customer.
final _customerLinkLimitsAttention = _linkLimits(
  id: 'customerLinkLimits',
  side: CounterpartSide.seller,
  permission: WorkspacePermission.issueInvoices,
  route: Routes.moneyCustomer,
);

/// The source [id]: a line for each link of [side] whose notice about the limit nobody confirmed, naming the business and
/// opening the record of [route], where the limit is confirmed or set.
AttentionSource _linkLimits({
  required String id,
  required CounterpartSide side,
  required WorkspacePermission permission,
  required String Function(String subject) route,
}) => figuredAttentionSource(
  id: id,
  features: const [WorkspaceFeature.interWorkspaceOrders],
  permissions: {permission},
  reads: [linkLimitNoticesProvider],
  single: (ref, workspaceId) async {
    final notices = await ref.watch(linkLimitNoticesProvider((workspaceId: workspaceId, side: side)).future);
    return WaitingFigure(
      count: notices.length,
      links: [for (final n in notices) (id: n.linkId, subject: n.subjectId, business: n.business)],
    );
  },
  lines: (_) => (figure) => [
    for (final link in figure.links)
      Attention(
        kind: AttentionKind.configuration,
        subject: id,
        action: AttentionAction.setLinkLimit,
        record: link.id,
        business: link.business,
        route: route(link.subject),
      ),
  ],
);
