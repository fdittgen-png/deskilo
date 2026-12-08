// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- one sales order (`/money/orders/:id`): the revision in force,
// its history and what the issuer may do now. A confirmed revision is shown as
// it was frozen (its amounts are the real issuer's); a draft shows none, they
// are worked out when it is confirmed. The page has the quote page's anatomy:
// its name in the bar, the state said once in the summary card, the action of
// the moment in the bottom bar (Confirm) and the corrections (amend, cancel,
// discard) behind the worded More. Every action is the server's decision: a
// refusal or a lost answer is said, and the order is read again.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../application/customer_order_commands.dart';
import '../../domain/customer_order.dart';
import '../../domain/goods_delivery.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../goods_delivery_section.dart';
import '../order_print.dart' show orderDocumentRevision;
import '../orders/order_invoice_sheet.dart';
import '../orders/order_page_parts.dart';
import '../orders/order_text.dart';
import '../quotes/quote_text.dart';
import 'money_view_data.dart';

class CustomerOrderScreen extends ConsumerStatefulWidget {
  const CustomerOrderScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<CustomerOrderScreen> createState() => _CustomerOrderScreenState();
}

class _CustomerOrderScreenState extends ConsumerState<CustomerOrderScreen> {
  bool _busy = false;
  String? _said;

  Future<void> _run(
    String workspaceId,
    Future<CommandOutcome<Object?>> Function(CustomerOrderCommands) act, {
    bool leave = false,
  }) async {
    setState(() {
      _busy = true;
      _said = null;
    });
    final outcome = await act(ref.read(customerOrderCommandProvider));
    if (!mounted) return;
    ref
      ..invalidate(customerOrdersProvider(workspaceId))
      ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: widget.orderId)));
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _said = switch (outcome) {
        CommandDone() => null,
        CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) => orderRefusalText(l10n, refusal),
        _ => l10n.orderUnreached,
      };
    });
    if (leave && outcome is CommandDone) context.go(Routes.moneyOrders);
  }

  /// Asks for the reason, then cancels; nothing happens when the issuer keeps the order.
  Future<void> _cancel(String workspaceId, CustomerOrder order) async {
    final reason = await askOrderCancel(context);
    if (reason == null || !mounted) return;
    await _run(workspaceId, (c) => c.cancel(workspaceId, order.id, reason: reason));
  }

  /// The corrections of the order, behind More: a draft is discarded (a first
  /// draft takes the order with it), a confirmed order is amended or cancelled.
  List<PageMoreEntry> _corrections(String workspaceId, CustomerOrder order) {
    final l10n = context.l10n;
    final draft = order.draft;
    return [
      PageMoreEntry.heading(key: const ValueKey('order-more-corrections'), label: l10n.invoicePageMoreCorrections),
      if (draft != null)
        PageMoreEntry(
          key: const ValueKey('order-discard'),
          label: l10n.quoteDiscardDraft,
          onSelected: () => unawaited(
            _run(
              workspaceId,
              (c) => c.discardDraft(workspaceId, order.id),
              leave: order.status == OrderStatus.draft,
            ),
          ),
        ),
      if (draft == null && order.status == OrderStatus.confirmed) ...[
        PageMoreEntry(
          key: const ValueKey('order-amend'),
          label: l10n.quoteAmend,
          onSelected: () => unawaited(_run(workspaceId, (c) => c.amend(workspaceId, order.id))),
        ),
        PageMoreEntry(
          key: const ValueKey('order-cancel'),
          label: l10n.orderCancelAction,
          onSelected: () => unawaited(_cancel(workspaceId, order)),
        ),
      ],
    ];
  }

  /// What the issuer does now, the main action last: a draft is edited and confirmed.
  /// The invoicing sheet; the order is read again when it closes with something done.
  Future<void> _invoice(String workspaceId, CustomerOrder order) async {
    final done = await OrderInvoicing.show(context, workspaceId: workspaceId, order: order);
    if (!done || !mounted) return;
    ref
      ..invalidate(customerOrdersProvider(workspaceId))
      ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: widget.orderId)));
  }

  List<Widget> _actions(String workspaceId, CustomerOrder order) {
    final l10n = context.l10n;
    final draft = order.draft;
    // #4623 SO3 -- a confirmed order is invoiced; an invoiced one opens its invoice
    if (order.invoice case final invoice?) {
      return [
        FilledButton(
          key: const ValueKey('order-open-invoice'),
          onPressed: () => context.go(Routes.invoice(invoice.id)),
          child: Text(l10n.quoteConvertOpenInvoice, textAlign: TextAlign.center),
        ),
      ];
    }
    if (draft == null) {
      if (order.status != OrderStatus.confirmed) return const [];
      return [
        FilledButton(
          key: const ValueKey('order-invoice'),
          onPressed: _busy ? null : () => unawaited(_invoice(workspaceId, order)),
          child: Text(l10n.orderInvoice, textAlign: TextAlign.center),
        ),
      ];
    }
    return [
      OutlinedButton(
        key: const ValueKey('order-edit'),
        onPressed: _busy ? null : () => context.go(Routes.moneyOrderEdit(order.id)),
        child: Text(l10n.quoteEditDraft, textAlign: TextAlign.center),
      ),
      FilledButton(
        key: const ValueKey('order-confirm'),
        onPressed: _busy
            ? null
            : () => unawaited(
                _run(
                  workspaceId,
                  (c) => c.confirm(workspaceId, order.id, revision: draft.revision, version: draft.draftVersion),
                ),
              ),
        child: Text(l10n.orderConfirm, textAlign: TextAlign.center),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canIssue = MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices');
    final id = workspace?.id;
    final read = id == null ? null : ref.watch(customerOrderProvider((workspaceId: id, orderId: widget.orderId)));
    // The bar and the actions say what was read: while the read has failed
    // they stay away, so nothing is offered on an answer of before.
    // #4414 kept: a guard on the actions, the failure is drawn by AsyncReadBody
    final order = read == null || read.hasError ? null : read.value;
    final acts = id != null && order != null && canIssue && (order.openForActions || order.invoice != null);
    final actions = acts ? _actions(id, order) : const <Widget>[];
    return Scaffold(
      appBar: AppBar(
        title: switch (order?.reference) {
          final reference? => PageTitle(l10n.orderPageTitle(reference), key: const ValueKey('order-title'), whenCut: reference),
          // An order never confirmed has no number yet.
          null => PageTitle(l10n.orderDocName, key: const ValueKey('order-title')),
        },
        leading: BackButton(key: const ValueKey('order-back'), onPressed: () => context.go(Routes.moneyOrders)),
        actions: [
          if (acts) PageMoreMenu(key: const ValueKey('order-more'), enabled: !_busy, entries: _corrections(id, order)),
        ],
      ),
      bottomNavigationBar: actions.isEmpty ? null : BottomActionBar(maxWidth: kReadingColumnWidth, actions: actions),
      body: id == null || read == null
          ? const SizedBox.shrink()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
                child: AsyncReadBody(
                  value: read,
                  refusal: (error) => error is OrderRefusal ? orderRefusalText(l10n, error) : null,
                  retryKey: const ValueKey('order-retry'),
                  onRetry: () => ref.invalidate(customerOrderProvider((workspaceId: id, orderId: widget.orderId))),
                  data: (order) => _Content(order: order, workspaceId: id, said: _said),
                ),
              ),
            ),
    );
  }
}

/// The order's sections, each a card: the summary, the lines and the revisions.
class _Content extends ConsumerWidget {
  const _Content({required this.order, required this.workspaceId, required this.said});

  final CustomerOrder order;
  final String workspaceId;

  /// What the last action answered when it was not done.
  final String? said;

  /// #4623 SO4 -- the revision the goods are delivered from: the one in force, once the order stands.
  OrderRevision? get _delivered =>
      order.status == OrderStatus.confirmed || order.status == OrderStatus.invoiced ? order.current : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = quoteCustomerNames(
      ref.watch(billingCustomersProvider(workspaceId)).value ?? const [], // empty-ok: the name only labels the order
    );
    final shown = order.shown;
    return ListView(
      padding: AppSpacing.mdAll,
      children: [
        if (said case final words?)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(
              words,
              key: const ValueKey('order-said'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        OrderSummaryCard(order: order, customer: names[order.subjectId]),
        if (shown != null) ...[const SizedBox(height: AppSpacing.md), OrderLinesCard(shown: shown)],
        // #4623 SO4 -- the order's goods leave on deliveries of their own
        if (_delivered case final inForce? when MoneyViewData.gates(ref).goodsDeliveryOn) ...[
          const SizedBox(height: AppSpacing.md),
          GoodsDeliverySection(
            workspaceId: workspaceId,
            source: GoodsDeliverySource.order,
            sourceId: order.id,
            lines: goodsLinesOfQuote(inForce.lines),
            canDeliver: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
            sourceNumber: order.reference ?? '',
            customer: (name: names[order.subjectId] ?? '', address: ''),
          ),
        ],
        if (order.revisions.length > 1) ...[const SizedBox(height: AppSpacing.md), OrderRevisionsCard(order: order)],
        // #4623 — the confirmation the customer receives, once the order was confirmed
        if (orderDocumentRevision(order) != null && order.status != OrderStatus.cancelled) ...[
          const SizedBox(height: AppSpacing.md),
          OrderDocumentCard(order: order, workspaceId: workspaceId),
        ],
      ],
    );
  }
}
