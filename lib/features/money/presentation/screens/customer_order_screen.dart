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
// #4795 -- the order is a record at its address: beside the orders table on a
// large window, a page of its own below it; its action of the moment is the
// bar's worded main action at the desk, the bottom bar's only on a phone.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/record_actions.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/real_moment_line.dart';
import '../../application/customer_order_commands.dart';
import '../../application/deliver_and_invoice.dart';
import '../../domain/business_link.dart';
import '../../domain/counterpart.dart';
import '../../domain/customer_order.dart';
import '../../domain/goods_delivery.dart';
import '../../domain/order_next_step.dart';
import '../../domain/sales_contribution.dart' show SalesContributionSource;
import '../../providers/all_at_once_providers.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../goods_delivery_row.dart' show DeliveryRows;
import '../goods_delivery_section.dart';
import '../order_print.dart' show orderDocumentRevision;
import '../orders/all_at_once_sheet.dart';
import '../orders/close_sales_rest.dart';
import '../orders/counterpart_card.dart';
import '../orders/counterpart_reason_shown.dart';
import '../orders/order_advance_card.dart';
import '../orders/order_collective_card.dart';
import '../orders/order_dates_parts.dart';
import '../orders/order_delivery_sheet.dart';
import '../orders/order_deposits_card.dart';
import '../orders/order_history_card.dart';
import '../orders/order_invoice_sheet.dart';
import '../orders/order_one_time_customer.dart';
import '../orders/order_page_parts.dart';
import '../orders/order_supply_card.dart';
import '../orders/order_text.dart';
import '../orders/sales_contribution_section.dart';
import '../other_server/remote_order_words.dart' show remoteSaleOpen;
import '../other_server/remote_sale_part.dart';
import '../quotes/quote_deposit_card.dart';
import '../quotes/quote_deposit_sheet.dart';
import '../quotes/quote_text.dart';
import '../sent_invoice.dart';
import '../standalone/line_asks.dart';
import '../widgets/linked_business_write.dart';
import 'money_view_data.dart';

class CustomerOrderScreen extends ConsumerStatefulWidget {
  const CustomerOrderScreen({super.key, required this.orderId, this.onClose});

  final String orderId;

  /// Set when the order stands beside the orders table: its close.
  final VoidCallback? onClose;

  @override
  ConsumerState<CustomerOrderScreen> createState() => _CustomerOrderScreenState();
}

class _CustomerOrderScreenState extends ConsumerState<CustomerOrderScreen> {
  bool _busy = false;
  String? _said;

  /// The rows of the order's deliveries, which its history leads to.
  final _deliveryRows = DeliveryRows();

  @override
  void dispose() {
    _deliveryRows.dispose();
    super.dispose();
  }

  /// Whether [_said] names a part of a line to be filled in, so that the editor opens at its field from here.
  bool _asksForPart = false;

  /// What the page says of an order that was not confirmed because [missing] is left out: the first part and its line,
  /// or the facts themselves where no part of a line is among them.
  void _sayMissing(List<String> missing) {
    final l10n = context.l10n;
    final part = missingSaid(l10n, missing, l10n.orderNotConfirmedMissing);
    _asksForPart = part != null;
    _said = part ?? orderRefusalText(l10n, OrderRefusal(OrderRefusalKind.incomplete, missing: missing));
  }

  /// Confirms [draft] as last saved, or says what it still lacks: the server would refuse it, so nothing is sent.
  void _confirm(String workspaceId, CustomerOrder order, OrderRevision draft) => draft.missing.isNotEmpty
      ? setState(() => _sayMissing(draft.missing))
      : unawaited(
          _run(
            workspaceId,
            (c) => c.confirm(workspaceId, order.id, revision: draft.revision, version: draft.draftVersion),
          ),
        );

  /// Runs [act], reads the order again and says a refusal; once it is done the page [goTo] opens, when one is named.
  Future<void> _run(
    String workspaceId,
    Future<CommandOutcome<Object?>> Function(CustomerOrderCommands) act, {
    String? goTo,
  }) async {
    setState(() {
      _busy = true;
      _said = null;
      _asksForPart = false;
    });
    final saves = SavedTables(ref, const ['customer_orders']);
    final outcome = await act(ref.read(customerOrderCommandProvider));
    if (goTo != null && outcome is CommandDone) {
      // the page is left first, and what was written is read again
      if (mounted) context.go(goTo);
      return saves.refresh();
    }
    // the buttons rest until the order, the list and its counts are there; a refusal may mean that they changed
    await saves.readAgain();
    if (!mounted) return;
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _said = switch (outcome) {
        CommandDone() => null,
        CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) =>
          orderRefusalText(l10n, refusal, format: appFormatOf(context)),
        _ => l10n.orderUnreached,
      };
      if (outcome case CommandRefused(refusal: Refusal(cause: OrderRefusal(kind: OrderRefusalKind.incomplete, :final missing)))) {
        _sayMissing(missing);
      }
    });
  }

  /// Who else reads the reason that is typed for [order], where it is shared.
  Widget _reasonShown(String workspaceId, CustomerOrder order) =>
      CounterpartReasonShown(workspaceId: workspaceId, kind: CounterpartKind.salesOrder, documentId: order.id);

  /// Asks for the reason, then cancels; nothing happens when the issuer keeps the order.
  Future<void> _cancel(String workspaceId, CustomerOrder order) async {
    final reason = await askOrderCancel(context, reader: _reasonShown(workspaceId, order));
    if (reason == null || !mounted) return;
    await _run(workspaceId, (c) => c.cancel(workspaceId, order.id, reason: reason));
  }

  /// Asks why the rest is closed, shows what the total becomes, and closes it.
  Future<void> _closeRest(String workspaceId, CustomerOrder order) => showCloseSalesRestSheet(
    context,
    workspaceId: workspaceId,
    orderId: order.id,
    reader: _reasonShown(workspaceId, order),
  );

  /// The corrections of the order, behind More: a draft is discarded (a first
  /// draft takes the order with it), a confirmed order is amended or cancelled.
  List<PageMoreEntry> _corrections(String workspaceId, CustomerOrder order) {
    final l10n = context.l10n;
    final draft = order.draft;
    final entries = [
      if (draft != null && !remoteSaleOpen(ref, workspaceId, order.id))
        PageMoreEntry(
          key: const ValueKey('order-discard'),
          label: l10n.quoteDiscardDraft,
          onSelected: () => unawaited(
            _run(
              workspaceId,
              (c) => c.discardDraft(workspaceId, order.id),
              goTo: order.status == OrderStatus.draft ? Routes.moneyOrders : null,
            ),
          ),
        ),
      if (draft == null && order.status == OrderStatus.confirmed) ...[
        if (order.current != null && order.restClosable)
          PageMoreEntry(
            key: const ValueKey('order-close-rest'),
            label: l10n.orderRestClose,
            onSelected: () => unawaited(_closeRest(workspaceId, order)),
          ),
        // a closed order holds what was delivered: it is neither changed nor cancelled again
        if (order.closed == null) ...[
          PageMoreEntry(
            key: const ValueKey('order-amend'),
            label: l10n.quoteAmend,
            onSelected: () => unawaited(
              _run(workspaceId, (c) => c.amend(workspaceId, order.id), goTo: Routes.moneyOrderEdit(order.id)),
            ),
          ),
          // while something of a delivery counts the order is invoiced or its rest closed instead
          if (order.cancellable)
            PageMoreEntry(
              key: const ValueKey('order-cancel'),
              label: l10n.orderCancelAction,
              onSelected: () => unawaited(_cancel(workspaceId, order)),
            ),
        ],
      ],
    ];
    if (entries.isEmpty) return entries;
    return [
      PageMoreEntry.heading(key: const ValueKey('order-more-corrections'), label: l10n.invoicePageMoreCorrections),
      ...entries,
    ];
  }

  /// The invoicing sheet, which reads the order and the list again once the invoice is issued.
  Future<void> _invoice(String workspaceId, CustomerOrder order) =>
      OrderInvoicing.show(
        context,
        workspaceId: workspaceId,
        order: order,
        deliveriesOn: MoneyViewData.gates(ref).goodsDeliveryOn,
      );

  /// The one press that delivers what is left of [order] and invoices it.
  Future<void> _allAtOnce(String workspaceId, CustomerOrder order, AllAtOnceOffer offer) async {
    final answer = await showAllAtOnce(
      context,
      terms: (workspaceId: workspaceId, profileId: order.current?.paymentTermProfileId, memberId: order.subjectId),
      offer: offer,
      orderId: order.id,
    );
    if (!mounted) return;
    setState(() => _said = answer is AtOnceStopped ? atOnceSaid(context, answer) : null);
  }

  /// What the issuer does now, the main action last and the other one beside it, as [orderSteps] says. While [rests],
  /// nothing that writes can be pressed: an action is on its way, or the order is being read again.
  List<RecordPageAction> _actions(String workspaceId, CustomerOrder order, {required bool rests}) {
    final l10n = context.l10n;
    final deliveriesOn = MoneyViewData.gates(ref).goodsDeliveryOn;
    final atOnce = orderAtOnce(ref, order, deliveriesOn: deliveriesOn);
    RecordPageAction act(SalesStep step, String key, VoidCallback onPressed) => RecordPageAction(
      key: ValueKey(key),
      label: orderStepLabel(l10n, order, step, deliveriesOn: deliveriesOn),
      beside: true,
      // nothing is pressed while a button may still come or go beside it
      onPressed: (rests || atOnce.reading) && step.writes ? null : onPressed,
    );
    return [
      for (final step in orderSteps(order, deliveriesOn: deliveriesOn, allAtOnce: atOnce.takesPlace).reversed)
        // an order from another server is confirmed back to that server, on its own card
        if (step != SalesStep.confirm || !remoteSaleOpen(ref, workspaceId, order.id)) switch (step) {
          SalesStep.edit => act(step, 'order-edit', () => context.go(Routes.moneyOrderEdit(order.id))),
          SalesStep.confirm => act(step, 'order-confirm', () => _confirm(workspaceId, order, order.draft!)),
          SalesStep.allAtOnce => act(
            step,
            'order-all-at-once',
            () => unawaited(_allAtOnce(workspaceId, order, atOnce.offer!)),
          ),
          SalesStep.deliver => act(step, 'order-deliver', () => unawaited(showOrderDeliverySheet(context, workspaceId: workspaceId, order: order))),
          SalesStep.openInvoice => act(
            step,
            'order-open-invoice',
            () => context.go(Routes.invoice(order.invoice!.id)),
          ),
          _ => act(step, 'order-invoice', () => unawaited(_invoice(workspaceId, order))),
        },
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
    final rests = _busy || read == null || !read.isCurrent;
    final actions = acts ? _actions(id, order, rests: rests) : const <RecordPageAction>[];
    // #4996 an order is numbered when created; a server before 1160 left a draft without one. An order of another
    // kind than a sales order is named by its kind.
    final title = switch (order) {
      final read? => orderPageTitle(l10n, read),
      null => l10n.orderDocName,
    };
    // #4795 -- the action of the moment in the bar at the desk, under the order on a phone
    final more = [
      if (acts) ...[
        ...recordMoreEntries(context, actions),
        ...orderDepositEntries(context, ref, id, order),
        ..._corrections(id, order),
      ],
      if (id != null && order != null)
        ...linkedWriteEntries(context, ref, (
          workspaceId: id,
          kind: NewLinkedRecordKind.customer,
          recordId: order.subjectId,
        ), title),
    ];
    final barActions = [
      ...recordBarActions(context, actions),
      if (more.isNotEmpty)
        PageMoreMenu(
          key: const ValueKey('order-more'),
          enabled: !rests,
          // a confirmed return order has no action of the moment, only its corrections
          entries: more,
        ),
    ];
    return Scaffold(
      appBar: switch (widget.onClose) {
        // beside the orders table: the order's own header and its close
        final close? => recordPaneBar(
          context,
          title: title,
          onClose: close,
          bottom: barActions.isEmpty ? null : recordPaneActionRow(barActions),
        ),
        null => pageBar(context, title: title, actions: barActions),
      },
      bottomNavigationBar: recordBottomBar(context, actions),
      body: id == null || read == null
          ? const SizedBox.shrink()
          : AsyncReadBody(
            value: read,
            refusal: (error) => error is OrderRefusal ? orderRefusalText(l10n, error) : null,
            retryKey: const ValueKey('order-retry'),
            onRetry: () => ref.invalidate(customerOrderProvider((workspaceId: id, orderId: widget.orderId))),
            data: (order) => _Content(
              order: order,
              workspaceId: id,
              said: _said,
              asksForPart: _asksForPart,
              deliveries: _deliveryRows,
            ),
          ),
    );
  }
}

/// The order's sections, each a card: the summary, the lines, the revisions and its history.
class _Content extends ConsumerWidget {
  const _Content({
    required this.order,
    required this.workspaceId,
    required this.said,
    required this.asksForPart,
    required this.deliveries,
  });

  /// The rows of the deliveries, which the history leads to.
  final DeliveryRows deliveries;

  final CustomerOrder order;
  final String workspaceId;

  /// What the last action answered when it was not done.
  final String? said;

  /// Whether [said] names a part of a line, which the editor is then opened at.
  final bool asksForPart;

  /// #4623 SO4 -- the revision the goods are delivered from: the one in force, once the order stands; none for a
  /// return order, on which no goods leave.
  OrderRevision? get _delivered =>
      order.movesGoods && (order.status == OrderStatus.confirmed || order.status == OrderStatus.invoiced)
          ? order.current
          : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = quoteCustomerNames(
      // the order may be of a customer met once, whom the customer list leaves out
      partiesForForm(ref.watch(billingCustomersWithOneTimeProvider(workspaceId)), filming: ref.watch(recordingPrivacyProvider)).value ?? const [], // empty-ok: the name only labels the order
    );
    final shown = order.shown;
    // every section is laid out, also out of sight: the history leads back up to a delivery
    return SingleChildScrollView(
      padding: AppSpacing.mdAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
          if (asksForPart) MissingWay(address: Routes.moneyOrderEditMissing(order.id), keyPrefix: 'order'),
          OrderSummaryCard(
            workspaceId: workspaceId,
            order: order,
            customer: names[order.subjectId],
            deliveriesOn: MoneyViewData.gates(ref).goodsDeliveryOn,
            // without the right to issue nothing can be pressed: the page says what comes next and who can
            mayAct: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
          ),
          RemoteSalePart(workspaceId: workspaceId, orderId: order.id, draft: order.draft),
          CounterpartCard(
            workspaceId: workspaceId,
            kind: CounterpartKind.salesOrder,
            documentId: order.id,
            partyId: order.subjectId,
            revision: order.status == OrderStatus.confirmed && order.movesGoods ? order.current?.revision : null,
            draftOpen: order.hasOpenChange || order.status == OrderStatus.draft,
          ),
          // what came in before the invoice, and its assignment once there is one
          OrderCollectiveCard(payment: order.payment),
          OrderAdvanceCard(
            order: order,
            workspaceId: workspaceId,
            customer: names[order.subjectId] ?? '',
            canIssue: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
          ),
          // a customer met once is said, and may be kept in the customer list
          OrderOneTimeCustomerCard(
            workspaceId: workspaceId,
            subjectId: order.subjectId,
            mayKeep: MoneyViewData.mayManageBillingCustomers(ref),
          ),
          if (shown != null) ...[const SizedBox(height: AppSpacing.md), OrderLinesCard(shown: shown), OrderSupplyCard(order: order, shown: shown, workspaceId: workspaceId)],
          // the list of a server that names every deposit; before it, the one of the quote
          OrderDepositsCard(
            order: order,
            workspaceId: workspaceId,
            customer: names[order.subjectId] ?? '',
            canIssue: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
          ),
          if (order.deposit case final deposit? when order.payment.deposits == null) ...[const SizedBox(height: AppSpacing.md), QuoteDepositCard(deposit: deposit, keys: 'order')],
          if (order.movesGoods && order.status != OrderStatus.cancelled && (shown?.lines.any((l) => l.suppliesGoods) ?? false))
            SalesContributionSection(workspaceId: workspaceId, source: SalesContributionSource.order, id: order.id),
          // the days the seller promised to ship, set without a revision while the order is not cancelled
          const SizedBox(height: AppSpacing.md),
          OrderShipDatesCard(
            order: order,
            workspaceId: workspaceId,
            canSet: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
          ),
          // #4623 SO4 -- the order's goods leave on deliveries of their own
          if (_delivered case final inForce? when MoneyViewData.gates(ref).goodsDeliveryOn) ...[
            const SizedBox(height: AppSpacing.md),
            GoodsDeliverySection(
              key: deliveries.section,
              rows: deliveries,
              workspaceId: workspaceId,
              source: GoodsDeliverySource.order,
              sourceId: order.id,
              lines: goodsLinesOfQuote(inForce.lines),
              canDeliver: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
              sourceNumber: order.reference ?? '',
              customer: () => SentInvoice(context, ref)
                  .customerNamed(workspaceId, order.subjectId, names[order.subjectId] ?? ''),
              delivery: order.delivery,
              destinations: lineDestinations(inForce.header.handover, inForce.lines),
              customerCodes: {for (final MapEntry(key: line, value: named) in inForce.lineCustomerCodes.entries) line: named.code},
              canTrack: MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices'),
            ),
          ],
          if (order.revisions.length > 1) ...[const SizedBox(height: AppSpacing.md), OrderRevisionsCard(order: order)],
          // who moved the order and when, as the server reads it from the order's rows
          const SizedBox(height: AppSpacing.md),
          OrderHistoryCard(
            workspaceId: workspaceId,
            orderId: order.id,
            invoiceId: order.invoice?.id,
            onDelivery: _delivered != null && MoneyViewData.gates(ref).goodsDeliveryOn ? deliveries.show : null,
          ),
          RealMomentLine.customerOrder(workspaceId: workspaceId, id: order.id),
          // #4623 — the confirmation the customer receives, once the order was confirmed
          if (orderDocumentRevision(order) != null && order.status != OrderStatus.cancelled) ...[
            const SizedBox(height: AppSpacing.md),
            OrderDocumentCard(order: order, workspaceId: workspaceId),
          ],
        ],
      ),
    );
  }
}
