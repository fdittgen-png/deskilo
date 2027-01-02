// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sales orders as a table, and as cards on a phone: what each row says, the chips and the columns. The server finds, sorts and
// counts them (records_table_served.dart); the rows are what is read so far.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/record_card_parts.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_order.dart';
import '../../domain/customer_quote.dart' show QuoteTotals;
import '../../domain/remote_order.dart';
import '../../providers/sales_list_providers.dart' show SalesListShown;
import '../other_server/remote_order_words.dart';
import '../quotes/quote_text.dart';
import 'order_backlog_view.dart' show deliveryStateChip;
import 'order_text.dart';

/// The table of the order list.
class OrdersTable extends StatelessWidget {
  const OrdersTable({
    super.key,
    required this.shown,
    required this.query,
    required this.served,
    required this.names,
    required this.namesOnly,
    required this.deliveriesOn,
    required this.remote,
  });

  /// The orders read so far; null while the first ones are.
  final SalesListShown<CustomerOrderRow>? shown;

  /// What is asked of the list now: the table opens with it.
  final RecordsQuery query;

  /// What the server says of the orders beside the rows, and how it is asked for others.
  final RecordsServed served;

  /// The orders that came from customers on other servers; empty where there are none, and then no row says anything of it.
  final List<RemoteOrder> remote;


  /// The customers' names by subject.
  final Map<String, String> names;

  /// Whether nobody is named but by [names]: invented names are shown.
  final bool namesOnly;

  /// #4623 SO4 -- goods leave on deliveries: what is ordered and not delivered is a filter.
  final bool deliveriesOn;

  /// One chip per stored state, whose id is the stored word an address names. Beside them the orders with goods left to deliver,
  /// those delivered in part, and the late ones. The server says how many each holds, and which rows it keeps.
  List<RecordChip<CustomerOrderRow>> _chips(AppLocalizations l10n) => [
    for (final status in OrderStatus.values) _chip(status.name, orderStatusLabel(l10n, status)),
    if (deliveriesOn) _chip('to-deliver', l10n.ordersToDeliver),
    if (deliveriesOn) _chip('part-delivered', l10n.orderDeliveryPartial),
    _chip('late', l10n.ordersLate),
  ];

  static RecordChip<CustomerOrderRow> _chip(String id, String label) => RecordChip(id: id, label: label, keeps: (_) => true);

  /// The customer's name: as the app shows it, and where it knows none as the server says it. While invented names are shown
  /// the server's is not.
  String _customer(CustomerOrderRow o) => names[o.subjectId] ?? (namesOnly ? '' : o.customerName);

  /// How much of an order's goods left; empty for an order that delivers none.
  RecordColumn<CustomerOrderRow> _deliveryColumn(AppLocalizations l10n) => RecordColumn(
      id: 'delivery',
      label: l10n.orderDeliveryColumn,
      rank: 3,
      staysBeside: false,
      flex: 3,
      sortKey: sortedByServer,
      cell: (_, o) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: deliveryStateChip(l10n, o.delivery?.state, word: o.delivery?.stateWord) ?? const SizedBox.shrink(),
      ),
    );

  /// Whether the order's invoice was paid, read from the invoice; empty before there is one.
  RecordColumn<CustomerOrderRow> _paymentColumn(AppLocalizations l10n) => RecordColumn(
    id: 'payment',
    label: l10n.invoicePageMorePayment,
    rank: 2,
    staysBeside: false,
    flex: 3,
    sortKey: sortedByServer,
    cell: (context, o) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: orderPaymentChip(context, o) ?? const SizedBox.shrink(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String day(DateTime? d) => d == null ? '' : quoteDate(context, d);
    String wanted(CustomerOrderRow o) => day(o.requestedOn);
    String amount(CustomerOrderRow o) => switch (o.totals) {
      final totals? => quoteAmount(context, totals),
      null when o.incomplete => l10n.draftTotalOpen,
      null => '',
    };
    return RecordsTable<CustomerOrderRow>(
      tableId: 'customer-orders',
      rows: shown?.rows ?? const [], // empty-ok: the table shows loading while none is read
      state: shown == null ? RecordsState.loading : RecordsState.ready,
      initialQuery: query,
      served: served,
      keyOf: (o) => o.id,
      searchText: (o) => '${o.reference ?? ''} ${_customer(o)}',
      onOpen: (o) => openRecord(context, Routes.moneyOrders, o.id),
      empty: EmptyState(key: const ValueKey('orders-empty'), icon: Icons.shopping_bag_outlined, title: l10n.ordersEmpty),
      chips: _chips(l10n),
      amountOf: (o) => switch (o.totals) {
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
          sortKey: sortedByServer,
          cell: (_, o) => Text(o.reference ?? ''),
        ),
        RecordColumn(
          id: 'type',
          label: l10n.orderTypeField,
          rank: 6,
          staysBeside: false,
          flex: 3,
          sortKey: sortedByServer,
          cell: (_, o) => Text(orderTypeLabel(l10n, o.type), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'customer',
          label: l10n.invoicingColCustomer,
          rank: 0,
          flex: 4,
          sortKey: sortedByServer,
          cell: (_, o) => Text(_customer(o), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'state',
          label: l10n.invoicingColStatus,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 3,
          sortKey: sortedByServer,
          cell: (_, o) => Align(alignment: AlignmentDirectional.centerStart, child: orderStateChip(l10n, o, deliveriesOn: deliveriesOn)),
        ),
        if (remote.isNotEmpty) remoteOrderColumn(l10n, (o) => remoteOrderOf(remote, o.id), sorts: false),
        if (deliveriesOn) _deliveryColumn(l10n),
        _paymentColumn(l10n),
        RecordColumn(
          id: 'wanted-by',
          label: l10n.orderFieldRequestedOn,
          kind: RecordColumnKind.date,
          rank: 4,
          staysBeside: false,
          flex: 3,
          sortKey: sortedByServer,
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
          sortKey: sortedByServer,
          cell: (_, o) => Text(day(o.shipOn)),
        ),
        RecordColumn(
          id: 'total',
          label: l10n.invoiceRegisterTotal,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          sortKey: sortedByServer,
          cell: (_, o) => Text(amount(o)),
        ),
      ],
      cardBuilder: (context, o) => _card(context, o, wanted: wanted(o), amount: amount(o)),
    );
  }

  /// The card of an order on a phone: its number and its customer, its amount, and where it stands.
  Widget _card(BuildContext context, CustomerOrderRow o, {required String wanted, required String amount}) {
    final l10n = context.l10n;
    final customer = _customer(o);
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
  Widget? _cardFacts(BuildContext context, CustomerOrderRow o, String wanted, StatusChip? standing) {
    final l10n = context.l10n;
    final facts = [
      if (wanted.isNotEmpty) Text(l10n.orderWantedBy(wanted)),
      if (remoteOrderOf(remote, o.id) case final sent?) RemoteOrderChip(order: sent),
      ?standing ?? (deliveriesOn ? deliveryStateChip(l10n, o.delivery?.state, word: o.delivery?.stateWord) : null),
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
