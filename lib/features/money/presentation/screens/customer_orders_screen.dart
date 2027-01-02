// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the sales orders of the business (`/money/orders`): what a
// billing customer ordered, and where each order stands. A records table like
// the quotes beside it: number, customer, state, the day it is wanted and the
// amount as columns (cards on a phone), a filter, the states as chips and the
// total per currency. A list that could not be read says so: it is never shown
// as "no orders". The right to issue invoices opens the New order door. A
// picker above the table shows one kind of order only (the server filters, and
// its counts then count that kind). Where goods leave on deliveries the same
// list also shows what is left to deliver, line by line (order_backlog_view.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/view_toggle.dart';
import '../../domain/counterpart.dart' show CounterpartSide;
import '../../domain/customer_order.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/sales_list_providers.dart';
import '../orders/counterpart_proposals.dart';
import '../orders/order_backlog_view.dart';
import '../orders/order_text.dart';
import '../orders/orders_table.dart';
import '../other_server/remote_order_words.dart';
import '../quotes/quote_text.dart';
import 'customer_order_screen.dart';
import 'money_view_data.dart';
import 'sales_list_served.dart';

class CustomerOrdersScreen extends ConsumerWidget {
  const CustomerOrdersScreen({super.key, this.customerId});

  /// The customer whose orders alone are shown at first; null: those of every customer.
  final String? customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gates = MoneyViewData.gates(ref);
    final workspace = gates.workspace;
    final canIssue = MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices');
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.ordersTitle,
        actions: [
          if (workspace != null && gates.canRentOut)
            IconButton(
              key: const ValueKey('orders-rental'),
              tooltip: l10n.spaceRentalRentOut,
              icon: const Icon(Icons.key_outlined),
              onPressed: () => context.push('${Routes.spaceRental}?mode=rent'),
            ),
          if (canIssue && workspace != null)
            pageBarAction(
              key: const ValueKey('order-new'),
              label: l10n.ordersNew,
              onPressed: () => context.go(Routes.moneyOrderNew),
            ),
          HelpDot(l10n.ordersTitle, anchor: MoneyHelpAnchor.moneyOrders),
        ],
      ),
      // #4795 -- a order opens at its address: beside the table on a large window, a page of its own below it
      body: workspace == null
          ? const SizedBox.shrink()
          : OpenRecord(
              listPath: Routes.moneyOrders,
              builder: (context, id) => ListDetailScaffold(
                id: 'customer-orders',
                paneStore: ref.watch(paneWidthStoreProvider),
                list: CounterpartProposals(
                  workspaceId: workspace.id,
                  side: CounterpartSide.seller,
                  child: _Body(workspaceId: workspace.id, customerId: customerId),
                ),
                selected: recordBesideList(context) ? id : null,
                onClose: () => closeRecord(context, Routes.moneyOrders),
                onMove: (id) => moveToRecord(context, Routes.moneyOrders, id),
                detail: (context, id) => CustomerOrderScreen(
                  key: ValueKey('order-record-$id'),
                  orderId: id,
                  onClose: () => closeRecord(context, Routes.moneyOrders),
                ),
              ),
            ),
    );
  }
}

/// The order list with what stands above it.
class _Body extends ConsumerStatefulWidget {
  const _Body({required this.workspaceId, this.customerId});

  final String workspaceId;
  final String? customerId;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

/// Holds the customer the list is narrowed to, until the person takes that away.
class _BodyState extends ConsumerState<_Body> {
  /// The customer the list was opened with; the list holds who is shown now.
  late String? _openedFor = widget.customerId;

  SalesListKey get _list => (workspaceId: workspaceId, customer: _openedFor);

  String get workspaceId => widget.workspaceId;

  @override
  void didUpdateWidget(_Body old) {
    super.didUpdateWidget(old);
    // the address of an open record names no customer: the list beside it stays as it is
    if (widget.customerId != null && widget.customerId != old.customerId) _openedFor = widget.customerId;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final deliveriesOn = MoneyViewData.gates(ref).goodsDeliveryOn;
    final remaining = deliveriesOn && ref.watch(orderListViewProvider) == OrderListView.remaining;
    final names = quoteCustomerNames(
      // an order may be of a customer met once, whom the customer list leaves out
      partiesForForm(ref.watch(billingCustomersWithOneTimeProvider(workspaceId)), filming: ref.watch(recordingPrivacyProvider)).value ?? const [], // empty-ok: the names only label the rows
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
              child: Text(l10n.ordersIntro, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.sm),
          child: _ListChoices(deliveriesOn: deliveriesOn, remaining: remaining),
        ),
        if (ref.watch(orderListAskingProvider(_list)).customer case final customer? when !remaining)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.sm),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: InputChip(
                key: const ValueKey('orders-customer'),
                label: Text(l10n.ordersOfCustomer(names[customer] ?? '')),
                onDeleted: ref.read(orderListAskingProvider(_list).notifier).everyCustomer,
              ),
            ),
          ),
        Expanded(
          child: remaining
              ? OrderBacklogView(workspaceId: workspaceId, names: names)
              : _orders(context, ref, names, deliveriesOn: deliveriesOn),
        ),
      ],
    );
  }

  /// The orders themselves, or why they could not be read.
  Widget _orders(BuildContext context, WidgetRef ref, Map<String, String> names, {required bool deliveriesOn}) {
    final pages = customerOrderPagesProvider(_list);
    final orders = ref.watch(pages);
    return switch (orders) {
      // A typed refusal keeps its own words, which the table's plain failure does not carry.
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ReadFailureBanner(
          error: error,
          refusal: error is OrderRefusal ? orderRefusalText(context.l10n, error) : null,
          retryKey: const ValueKey('orders-retry'),
          onRetry: () => ref.invalidate(pages),
        ),
      ),
      _ => OrdersTable(
        key: ValueKey(_list),
        shown: orders.value,
        query: ref.read(orderListAskingProvider(_list)).table,
        served: servedList(
          orders,
          onQuery: ref.read(orderListAskingProvider(_list).notifier).table,
          onMore: () => unawaited(ref.read(pages.notifier).showMore()),
        ),
        names: names,
        namesOnly: ref.watch(recordingPrivacyProvider),
        deliveriesOn: deliveriesOn,
        remote: remoteOrdersListed(ref, workspaceId, remoteSaleRight, [
          for (final o in orders.value?.rows ?? const <CustomerOrderRow>[]) o.id, // empty-ok: nothing is shown yet
        ]),
      ),
    };
  }
}

/// What stands above the list: where goods leave on deliveries, the orders or what is left to deliver of them; and, over
/// the orders, one kind of order only or every kind.
class _ListChoices extends ConsumerWidget {
  const _ListChoices({required this.deliveriesOn, required this.remaining});

  final bool deliveriesOn;

  /// Whether what is left to deliver is shown.
  final bool remaining;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (deliveriesOn)
          ViewToggle<OrderListView>(
            key: const ValueKey('orders-view'),
            options: [
              ViewToggleOption(
                value: OrderListView.orders,
                icon: Icons.shopping_bag_outlined,
                label: l10n.ordersTitle,
              ),
              ViewToggleOption(
                value: OrderListView.remaining,
                icon: Icons.local_shipping_outlined,
                label: l10n.ordersRemainingToDeliver,
              ),
            ],
            selected: remaining ? OrderListView.remaining : OrderListView.orders,
            onChanged: (view) => ref.read(orderListViewProvider.notifier).choose(view),
          ),
        if (!remaining)
          AppCompactDropdown<OrderType?>(
            key: const ValueKey('orders-type-filter'),
            semanticLabel: l10n.orderTypeField,
            value: ref.watch(orderListTypeProvider),
            items: [
              (null, l10n.orderTypeAll),
              for (final t in OrderType.values) (t, orderTypeLabel(l10n, t)),
            ],
            itemKey: (t) => ValueKey('orders-type-${t?.wire ?? 'all'}'),
            onChanged: (t) => ref.read(orderListTypeProvider.notifier).choose(t),
          ),
      ],
    );
  }
}
