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
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/parties/joined_records.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_card_parts.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/view_toggle.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/counterpart.dart' show CounterpartSide;
import '../../domain/customer_order.dart';
import '../../domain/customer_quote.dart' show QuoteTotals;
import '../../domain/order_next_step.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/money_workspace_seam.dart' show joinedRecordsProvider;
import '../../providers/remote_order_providers.dart';
import '../orders/counterpart_proposals.dart';
import '../orders/order_backlog_view.dart';
import '../orders/order_text.dart';
import '../other_server/remote_order_words.dart';
import '../quotes/quote_text.dart';
import 'customer_order_screen.dart';
import 'money_view_data.dart';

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
  late String? _customer = widget.customerId;

  String get workspaceId => widget.workspaceId;

  @override
  void didUpdateWidget(_Body old) {
    super.didUpdateWidget(old);
    // the address of an open record names no customer: the list beside it stays as it is
    if (widget.customerId != null && widget.customerId != old.customerId) _customer = widget.customerId;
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
        if (_customer case final customer? when !remaining)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.sm),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: InputChip(
                key: const ValueKey('orders-customer'),
                label: Text(l10n.ordersOfCustomer(names[customer] ?? '')),
                onDeleted: () => setState(() => _customer = null),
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
    final orders = ref.watch(customerOrdersProvider(workspaceId));
    final joined = ref.watch(joinedRecordsProvider).value ?? JoinedRecords.none; // empty-ok: the customer's own orders stand until it answers
    return switch (orders) {
      // A typed refusal keeps its own words, which the table's plain failure does not carry.
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: ReadFailureBanner(
          error: error,
          refusal: error is OrderRefusal ? orderRefusalText(context.l10n, error) : null,
          retryKey: const ValueKey('orders-retry'),
          onRetry: () => ref.invalidate(customerOrdersProvider(workspaceId)),
        ),
      ),
      _ => _OrdersTable(
        orders: [
          for (final o in orders.value?.orders ?? const <CustomerOrder>[]) // empty-ok: the table shows loading while it is not read
            if (_customer == null || joined.recordsOf(_customer!).contains(o.subjectId)) o,
        ],
        // the server counts the orders of every customer: no number is said over those of one
        counts: _customer == null ? orders.value?.counts : null,
        state: orders.hasValue ? RecordsState.ready : RecordsState.loading,
        names: names,
        deliveriesOn: deliveriesOn,
        remote: remoteOrdersListed(ref, workspaceId, remoteSaleRight, [for (final o in orders.value?.orders ?? const <CustomerOrder>[]) o.id]), // empty-ok: nothing is shown yet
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

class _OrdersTable extends StatelessWidget {
  const _OrdersTable({
    required this.orders,
    required this.counts,
    required this.state,
    required this.names,
    required this.deliveriesOn,
    required this.remote,
  });

  final List<CustomerOrder> orders;

  /// The orders that came from customers on other servers; empty where there are none, and then no row says anything of it.
  final List<RemoteOrder> remote;

  /// How many orders each state holds, as the server counted them with the list; null: no number is said.
  final OrderCounts? counts;
  final RecordsState state;

  /// The customers' names by subject.
  final Map<String, String> names;

  /// #4623 SO4 -- goods leave on deliveries: what is ordered and not delivered is a filter.
  final bool deliveriesOn;

  /// One chip per stored state with the count the server answered; the chip ids are the stored words an address names.
  /// Beside them the orders with goods left to deliver, those delivered in part, and the late ones.
  List<RecordChip<CustomerOrder>> _chips(AppLocalizations l10n) => [
    for (final status in OrderStatus.values)
      RecordChip(
        id: status.name,
        label: orderStatusLabel(l10n, status),
        keeps: (o) => o.status == status,
        total: counts?.of(status),
      ),
    if (deliveriesOn) RecordChip(id: 'to-deliver', label: l10n.ordersToDeliver, keeps: (o) => o.goodsToDeliver),
    if (deliveriesOn)
      RecordChip(
        id: 'part-delivered',
        label: l10n.orderDeliveryPartial,
        keeps: (o) => o.delivery?.state == OrderDeliveryState.partial,
      ),
    // goods left to deliver past their day, as the server reads it for each order
    RecordChip(id: 'late', label: l10n.ordersLate, keeps: (o) => o.ship.late),
  ];

  /// How much of an order's goods left; empty for an order that delivers none.
  RecordColumn<CustomerOrder> _deliveryColumn(AppLocalizations l10n) => RecordColumn(
      id: 'delivery',
      label: l10n.orderDeliveryColumn,
      rank: 3,
      staysBeside: false,
      flex: 3,
      sortKey: (o) => o.delivery?.state.index ?? -1,
      cell: (_, o) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: orderDeliveryChip(l10n, o.delivery) ?? const SizedBox.shrink(),
      ),
    );

  /// Whether the order's invoice was paid, read from the invoice; empty before there is one.
  RecordColumn<CustomerOrder> _paymentColumn(AppLocalizations l10n) => RecordColumn(
    id: 'payment',
    label: l10n.invoicePageMorePayment,
    rank: 2,
    staysBeside: false,
    flex: 3,
    sortKey: (o) => o.payment.state.index,
    cell: (context, o) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: orderPaymentChip(context, o) ?? const SizedBox.shrink(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String customer(CustomerOrder o) => names[o.subjectId] ?? '';
    String day(DateTime? d) => d == null ? '' : quoteDate(context, d);
    String wanted(CustomerOrder o) => day(o.shown?.requestedOn);
    String amount(CustomerOrder o) => switch (o.saidTotals) {
      final totals? => quoteAmount(context, totals),
      null when o.shown?.missing.isNotEmpty ?? false => l10n.draftTotalOpen,
      null => '',
    };
    return RecordsTable<CustomerOrder>(
      tableId: 'customer-orders',
      rows: orders,
      state: state,
      keyOf: (o) => o.id,
      searchText: (o) => '${o.reference ?? ''} ${customer(o)}',
      onOpen: (o) => openRecord(context, Routes.moneyOrders, o.id),
      empty: EmptyState(key: const ValueKey('orders-empty'), icon: Icons.shopping_bag_outlined, title: l10n.ordersEmpty),
      chips: _chips(l10n),
      amountOf: (o) => switch (o.saidTotals) {
        final totals? => (currency: totals.currency, minor: totals.totalCents),
        null => null,
      },
      amountColumn: 'total',
      formatAmount: (currency, minor) => quoteAmount(context, QuoteTotals(totalCents: minor, currency: currency)),
      columns: [
        RecordColumn(
          id: 'number',
          label: l10n.invoiceRegisterNumber,
          kind: RecordColumnKind.documentNumber,
          flex: 2,
          hideable: false,
          sortKey: (o) => DocumentNumber(o.reference ?? ''),
          cell: (_, o) => Text(o.reference ?? ''),
        ),
        RecordColumn(
          id: 'type',
          label: l10n.orderTypeField,
          rank: 6,
          staysBeside: false,
          flex: 3,
          sortKey: (o) => o.type.index,
          cell: (_, o) => Text(orderTypeLabel(l10n, o.type), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'customer',
          label: l10n.invoicingColCustomer,
          rank: 0,
          flex: 4,
          sortKey: customer,
          cell: (_, o) => Text(customer(o), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'state',
          label: l10n.invoicingColStatus,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 3,
          sortKey: (o) => o.status.index,
          cell: (_, o) => Align(alignment: AlignmentDirectional.centerStart, child: orderStateChip(l10n, o, deliveriesOn: deliveriesOn)),
        ),
        if (remote.isNotEmpty) remoteOrderColumn(l10n, (o) => remoteOrderOf(remote, o.id)),
        if (deliveriesOn) _deliveryColumn(l10n),
        _paymentColumn(l10n),
        RecordColumn(
          id: 'wanted-by',
          label: l10n.orderFieldRequestedOn,
          kind: RecordColumnKind.date,
          rank: 4,
          staysBeside: false,
          flex: 3,
          sortKey: (o) => o.shown?.requestedOn ?? DateTime(0),
          cell: (_, o) => Text(wanted(o)),
        ),
        // the day the seller promised to ship the whole order; empty when the lines have days of their own or none
        RecordColumn(
          id: 'ships-on',
          label: l10n.orderFieldShipsOn,
          kind: RecordColumnKind.date,
          rank: 5,
          staysBeside: false,
          flex: 3,
          sortKey: (o) => o.ship.shipOn ?? DateTime(0),
          cell: (_, o) => Text(day(o.ship.shipOn)),
        ),
        RecordColumn(
          id: 'total',
          label: l10n.invoiceRegisterTotal,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          sortKey: (o) => o.saidTotals?.totalCents ?? 0,
          cell: (_, o) => Text(amount(o)),
        ),
      ],
      cardBuilder: (context, o) => _card(context, o, wanted: wanted(o), amount: amount(o)),
    );
  }

  /// The card of an order on a phone: its number and its customer, its amount, and where it stands.
  Widget _card(BuildContext context, CustomerOrder o, {required String wanted, required String amount}) {
    final l10n = context.l10n;
    final customer = names[o.subjectId] ?? '';
    // Its number and its customer name the card (#4996: a draft has its number too).
    // An order of another kind than a sales order says its kind first.
    final head = [
      if (o.type != OrderType.sales) CardPart.words(orderTypeLabel(l10n, o.type)),
      if (o.reference case final number?) CardPart.figure(number),
      if (customer.isNotEmpty) CardPart.words(customer),
    ];
    final status = orderRowChip(context, o, deliveriesOn: deliveriesOn);
    // Where an order stands, or how much came of a closed one, takes a line of its own; a stored state stands beside
    // the amount.
    final standing = o.closed != null || orderStandingText(context, o, deliveriesOn: deliveriesOn) != null;
    return ListTile(
      key: ValueKey('order-row-${o.id}'),
      title: RecordCardLine(head.isEmpty ? [CardPart.words(l10n.orderDocName)] : head),
      subtitle: _cardFacts(context, o, wanted, standing ? status : null),
      trailing: RecordCardEnd(children: [if (amount.isNotEmpty) Text(amount), if (!standing) status]),
    );
  }

  /// Under the name of a card: the day it is wanted by and where the order stands ([standing] says its delivery and its
  /// invoice at once), else what is delivered and how it is paid; null when there is nothing to say.
  Widget? _cardFacts(BuildContext context, CustomerOrder o, String wanted, StatusChip? standing) {
    final l10n = context.l10n;
    final facts = [
      if (wanted.isNotEmpty) Text(l10n.orderWantedBy(wanted)),
      if (remoteOrderOf(remote, o.id) case final sent?) RemoteOrderChip(order: sent),
      ?standing ?? (deliveriesOn ? orderDeliveryChip(l10n, o.delivery) : null),
      if (standing == null || o.amendment != null) ?orderPaymentChip(context, o),
    ];
    return facts.isEmpty
        ? null
        : Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [for (final fact in facts) WholeOnCard(child: fact)],
          );
  }
}
