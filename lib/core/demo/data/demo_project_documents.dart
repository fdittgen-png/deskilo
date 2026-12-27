// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What belongs to a project of the Demo beside its work, by the rules of the server's `project_documents` and of the
// orders and bills in its `project_overview`: customer orders and their invoices, the invoices of the work, credit notes,
// purchase orders and bills, each once.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;

import '../seed/purchasing/demo_purchasing_domain.dart';
import 'demo_money.dart';
import 'demo_orders_domain.dart' show CustomerOrder, OrderStatus;
import 'money/demo_payment_apply.dart' show demoStillDue;

/// The orders and bills of a business, as far as the person who looks may see them. [namesOrders] says whether they may
/// see the purchase orders too, which their bills are found by.
typedef DemoProjectRecords = ({
  List<CustomerOrder> orders,
  List<PurchaseOrder> purchaseOrders,
  List<PurchaseDetail> bills,
  Map<String, String> billOrders,
  bool namesOrders,
});

/// The records of a business that keeps none, or shows none to the person who looks.
const DemoProjectRecords demoNoProjectRecords = (
  orders: [],
  purchaseOrders: [],
  bills: [],
  billOrders: {},
  namesOrders: false,
);

/// The orders and bills of one project with what they come to, before VAT in minor units.
class DemoProjectBooks {
  DemoProjectBooks({
    required this.row,
    required this.work,
    required this.records,
    required this.sales,
    required this.currency,
    required this.dayOf,
  });

  /// The project as its book keeps it.
  final Map<String, Object?> row;

  /// Its id.
  String get project => row['id']! as String;

  /// Its entries.
  final List<Map<String, Object?>> work;
  final DemoProjectRecords records;

  /// The drafts and invoices of the business; asked only when the project has something on one.
  final DemoStandaloneInvoiceCommands Function() sales;

  /// The money of the business; null where nobody knows it, which takes every document as written in it.
  final String? currency;

  /// The day a moment falls on in the business, `yyyy-mm-dd`.
  final String Function(DateTime at) dayOf;

  late final _orders = [
    for (final o in records.orders)
      if (o.projectId == project) o,
  ];
  late final _purchaseOrders = [
    for (final o in records.purchaseOrders)
      if (o.projectId == project) o,
  ];

  /// The bills entries of the project name: their cost is the entry's.
  late final _billsOfWork = {for (final e in work) ?e['bill']};

  bool _ours(String? written) => currency == null || written == null || written == currency;

  /// Whether the bill [id] follows a purchase order of the project.
  bool _followsOrder(String id) => _purchaseOrders.any((o) => o.id == records.billOrders[id]);

  /// The invoices of the orders by the id of the order.
  Map<String, Invoice> _invoicesOfOrders(DemoMoney money) => {
    for (final o in _orders)
      if (o.invoice case final made?) o.id: ?money.invoices.where((i) => i.id == made.id).firstOrNull,
  };

  /// What the figures say of the orders; [counted] are the invoices whose open amount the work counts already.
  ({Map<String, int>? orders, int unpaid, int elsewhere}) orderFigures(Set<String> counted) {
    if (_orders.isEmpty) return (orders: null, unpaid: 0, elsewhere: 0);
    final money = sales().money;
    var ordered = 0, invoiced = 0, paid = 0, unpaid = 0, elsewhere = 0, some = false;
    for (final o in _orders) {
      final inForce = o.current;
      if (inForce == null || (o.status != OrderStatus.confirmed && o.status != OrderStatus.invoiced)) continue;
      if (!_ours(inForce.currency)) {
        elsewhere++;
        continue;
      }
      some = true;
      ordered += inForce.totals?.netCents ?? 0;
    }
    for (final i in _invoicesOfOrders(money).values.where((i) => _stands(money, i))) {
      if (!_ours(i.currency)) {
        elsewhere++;
        continue;
      }
      final due = demoStillDue(money, i);
      final net = _creditsOf(money, i.id).where((c) => !c.isVoided).fold(_netOf(i), (sum, c) => sum + _netOf(c));
      invoiced += net;
      if (due == 0) paid += net;
      if (!counted.contains(i.id)) unpaid += due;
    }
    return (
      orders: some ? {'ordered': ordered, 'invoiced': invoiced, 'paid': paid} : null,
      unpaid: unpaid,
      elsewhere: elsewhere,
    );
  }

  /// What the bills of the project's purchase orders cost that no entry names, and how many of their lines do not say
  /// their amount before VAT. A bill in another currency stands in no sum. Only bills of the days [on] says yes to count;
  /// without it all do.
  ({int net, int withVat, int elsewhere}) billFigures({bool Function(String day)? on}) {
    var net = 0, withVat = 0, elsewhere = 0;
    for (final b in records.bills) {
      final id = b.summary.id;
      final counts = b.summary.state == PurchaseState.approved || b.summary.state == PurchaseState.pending;
      if (b.summary.kind != PurchaseKind.bill || !counts || !_followsOrder(id) || _billsOfWork.contains(id)) continue;
      if (on != null && !on(_billDay(b.summary))) continue;
      if (!_ours(b.summary.currency)) {
        elsewhere++;
        continue;
      }
      net += b.lines.fold(0, (sum, l) => sum + (l.netCents ?? 0));
      withVat += b.lines.where((l) => l.netCents == null).length;
    }
    return (net: net, withVat: withVat, elsewhere: elsewhere);
  }

  /// What the invoices of the orders and of the work come to before VAT on the days [on] says yes to, each whole and in its
  /// own month, less the credit notes of those days. One that was voided or replaced was no sale; one in another currency
  /// is counted and stands in no sum.
  ({int net, int elsewhere}) salesOn(bool Function(String day) on) {
    final named = {for (final e in work) ?e['invoice']};
    if (_orders.isEmpty && named.isEmpty) return (net: 0, elsewhere: 0);
    final commands = sales(), money = commands.money;
    final ids = {
      for (final i in _invoicesOfOrders(money).values) i.id,
      for (final draft in named) ?commands.drafts[draft]?.invoiceId,
    };
    var net = 0, elsewhere = 0;
    for (final i in money.invoices.where((i) => ids.contains(i.id) && !i.isVoided && i.settledByInvoiceId == null)) {
      for (final part in [i, ..._creditsOf(money, i.id).where((c) => !c.isVoided)]) {
        if (!on(_invoiceDay(part))) continue;
        if (_ours(i.currency)) {
          net += _netOf(part);
        } else {
          elsewhere++;
        }
      }
    }
    return (net: net, elsewhere: elsewhere);
  }

  /// The day [i] counts on: the first of the month it is for, else the day it was issued.
  String _invoiceDay(Invoice i) => switch (i.period) {
    final month? when month.isNotEmpty => '$month-01',
    _ => dayOf(i.issuedAt),
  };

  /// The date of the bill [b]: its own, else the day it came.
  String _billDay(PurchaseSummary b) => switch (b.originalDate) {
    final date? => _dateOnly(date),
    null => _momentDay(b.receivedOn),
  };

  /// The answer to `documents`: each once, the newest first; of two of one day the one that follows the other first.
  Map<String, Object?> documents() {
    final rows = [
      for (final o in _orders)
        {
          'kind': 'order',
          'id': o.id,
          'number': ?_named(o.reference),
          'day': _orderDay(o),
          'net': ?o.current?.totals?.netCents,
          'currency': o.shown?.currency,
          'state': o.status.name,
        },
      ..._invoiceRows(),
      if (records.namesOrders)
        for (final o in _purchaseOrders)
          {
            'kind': 'purchase_order',
            'id': o.id,
            'number': ?_named(o.shownNumber ?? o.reference),
            'day': _momentDay(o.sentAt ?? o.createdAt),
            'net': o.state == PurchaseOrderState.closed ? o.acceptedCents : o.netCents,
            'currency': o.currency,
            'state': _purchaseState(o),
          },
      for (final b in records.bills)
        if (b.summary.kind == PurchaseKind.bill && (_followsOrder(b.summary.id) || _billsOfWork.contains(b.summary.id)))
          {
            'kind': 'bill',
            'id': b.summary.id,
            'number': ?_named(b.summary.reference),
            'day': _momentDay(b.summary.receivedOn),
            'net': ?_netOfBill(b),
            'currency': b.summary.currency,
            'state': b.summary.state.name,
            'of': ?(records.namesOrders ? records.billOrders[b.summary.id] : null),
          },
    ];
    final placed = rows.indexed.toList()
      ..sort((a, b) {
        final day = '${b.$2['day']}'.compareTo('${a.$2['day']}');
        if (day != 0) return day;
        final step = _step(b.$2).compareTo(_step(a.$2));
        return step != 0 ? step : a.$1.compareTo(b.$1);
      });
    return {
      'documents': [for (final (_, row) in placed) row],
    };
  }

  /// The invoices of the orders and of the work, and their credit notes.
  Iterable<Map<String, Object?>> _invoiceRows() sync* {
    final named = [
      for (final e in work)
        if (e['invoice'] case final String draft) draft,
    ];
    if (_orders.isEmpty && named.isEmpty) return;
    final commands = sales(), money = commands.money;
    final ofOrder = {for (final MapEntry(key: order, value: i) in _invoicesOfOrders(money).entries) i.id: order};
    final ofWork = {for (final draft in named) ?commands.drafts[draft]?.invoiceId};
    for (final i in money.invoices.where((i) => ofOrder.containsKey(i.id) || ofWork.contains(i.id))) {
      yield {
        ..._issued('invoice', i),
        'state': _paymentOf(money, i),
        'of': ?ofOrder[i.id],
      };
      for (final c in _creditsOf(money, i.id)) {
        yield {
          ..._issued('credit_note', c),
          if (c.isVoided) 'state': 'void',
          'of': i.id,
        };
      }
    }
  }

  /// What the invoice or credit note [i] says of itself, as a document of the [kind].
  Map<String, Object?> _issued(String kind, Invoice i) => {
    'kind': kind,
    'id': i.id,
    'number': ?_named(i.number),
    'day': dayOf(i.issuedAt),
    'net': _netOf(i),
    'currency': i.currency,
  };

  /// The day [o] was ordered on, by what is in force or else by its draft.
  String _orderDay(CustomerOrder o) => _dateOnly((o.current ?? o.shown)!.orderedOn);

  /// The day of the moment [at], which every document of the Demo has.
  String _momentDay(DateTime? at) => dayOf(at!);
}

/// The day of [date], which is a day already and no moment.
String _dateOnly(DateTime date) => date.toIso8601String().substring(0, 10);

/// [number], or null for a document that has none.
String? _named(String? number) => number == null || number.isEmpty ? null : number;

/// How far down the way from an order to its credit note a document stands.
int _step(Map<String, Object?> row) => switch (row['kind']) {
  'credit_note' => 3,
  'invoice' || 'bill' => 2,
  _ => 1,
};

/// The state the server keeps for [o]: a closed rest leaves it as it was.
String _purchaseState(PurchaseOrder o) =>
    (o.state == PurchaseOrderState.closed ? PurchaseOrderState.partlyReceived : o.state).wire;

/// What [bill] comes to before VAT; null while one of its lines does not say it.
int? _netOfBill(PurchaseDetail bill) =>
    bill.lines.any((l) => l.netCents == null) ? null : bill.lines.fold<int>(0, (sum, l) => sum + l.netCents!);

/// What [invoice] comes to before VAT; the whole of one that states no VAT.
int _netOf(Invoice invoice) =>
    invoice.vatTotals.isEmpty ? invoice.totalCents : invoice.vatTotals.fold(0, (sum, t) => sum + t.netCents);

/// The credit notes on the invoice [id], also those that were voided.
Iterable<Invoice> _creditsOf(DemoMoney money, String id) => money.invoices.where((c) => c.creditOfInvoiceId == id);

/// What the credit notes that stand take off the invoice [id], VAT included.
int _creditedOn(DemoMoney money, String id) =>
    _creditsOf(money, id).where((c) => !c.isVoided).fold(0, (sum, c) => sum - c.totalCents);

/// Whether [invoice] still stands: not voided, not replaced by a settlement, not credited in full.
bool _stands(DemoMoney money, Invoice invoice) {
  final credited = _creditedOn(money, invoice.id);
  return !invoice.isVoided && invoice.settledByInvoiceId == null && (credited == 0 || credited < invoice.totalCents);
}

/// How far [invoice] is paid, in the server's word; a payment that waits for its confirmation pays nothing yet.
String _paymentOf(DemoMoney money, Invoice invoice) {
  if (invoice.isVoided) return 'void';
  final credited = _creditedOn(money, invoice.id), left = invoice.totalCents - credited;
  if (left <= 0) return credited > 0 ? 'credited' : 'paid';
  final match = money.invoiceMatchesStore[invoice.id];
  if (match == null || match.pending) return 'unpaid';
  if (match.resolution != 'under_accepted' || match.paidCents >= left) return 'paid';
  return match.paidCents > 0 ? 'partly' : 'unpaid';
}
