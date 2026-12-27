// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two orders the Atelier and Kessler Conseil both have when the Demo opens, as each business keeps its own: the
// Atelier's purchase order among its orders to suppliers, Kessler Conseil's sales order among its orders. Of the cushions
// Kessler Conseil has fewer than it confirmed, and a week later: its change waits for the Atelier. Of the exercise bands it
// confirmed another price than the Atelier ordered at, and neither took the other's. How the two belong together is laid
// down in demo_counterpart_seed.
import '../../time/calendar_days.dart';
import '../data/fake_customer_orders.dart';
import '../data/purchase_order_repository.dart';
import '../data/quotes/demo_quotes_domain.dart' show StandaloneLine;
import '../demo_space_ids.dart';
import 'demo_party_seed.dart' show demoMemberSupplierId;
import 'purchasing/demo_purchasing_domain.dart';

/// A line both documents of a shared order have: its words, how many the Atelier ordered, and at which price in cents.
typedef DemoSharedLine = ({String saleId, String description, int quantity, int cents});

/// What Kessler Conseil's order says otherwise than the Atelier's: how many it can send of its first line, at which price,
/// and how many days later than wanted.
typedef DemoSoldOtherwise = ({int quantity, int cents, int laterDays});

/// One order the two businesses share, as both documents of it are laid down.
class DemoSharedOrder {
  const DemoSharedOrder({
    required this.number,
    required this.purchaseId,
    required this.saleId,
    required this.sentDaysAgo,
    required this.confirmedDaysAgo,
    required this.wantedInDays,
    required this.lines,
    required this.sold,
    this.changedDaysAgo,
  });

  /// Its number among the Atelier's orders of the year.
  final int number;
  final String purchaseId, saleId;
  final int sentDaysAgo, confirmedDaysAgo, wantedInDays;
  final List<DemoSharedLine> lines;
  final DemoSoldOtherwise sold;

  /// When Kessler Conseil changed the order it had confirmed as it was sent; null where it confirmed it otherwise at once.
  final int? changedDaysAgo;

  /// The line of the Atelier's order each line of Kessler Conseil's belongs to.
  Map<String, String> get matches => {for (final (i, l) in lines.indexed) l.saleId: '${i + 1}'};

  /// The last revision Kessler Conseil confirmed.
  int get saleRevision => changedDaysAgo == null ? 1 : 2;

  /// The day the Atelier wants the goods by, seen from [now].
  DateTime wantedOn(DateTime now) => addCalendarDays(DateTime(now.year, now.month, now.day), wantedInDays);
}

/// The order of which a change waits for the Atelier.
const demoCushionOrder = DemoSharedOrder(
  number: 7,
  purchaseId: 'demo-order-cushions',
  saleId: 'kessler-order-cushions',
  sentDaysAgo: 6,
  confirmedDaysAgo: 5,
  changedDaysAgo: 1,
  wantedInDays: 8,
  lines: [
    (saleId: 'kessler-line-cushions', description: 'Meditation cushion', quantity: 20, cents: 2400),
    (saleId: 'kessler-line-bolsters', description: 'Bolster', quantity: 6, cents: 1800),
  ],
  sold: (quantity: 16, cents: 2400, laterDays: 7),
);

/// The order of which the two documents differ: the Atelier ordered the bands for less than Kessler Conseil confirmed.
const demoBandOrder = DemoSharedOrder(
  number: 8,
  purchaseId: 'demo-order-bands',
  saleId: 'kessler-order-bands',
  sentDaysAgo: 12,
  confirmedDaysAgo: 10,
  wantedInDays: 5,
  lines: [(saleId: 'kessler-line-bands', description: 'Exercise band', quantity: 30, cents: 650)],
  sold: (quantity: 30, cents: 720, laterDays: 0),
);

/// The unit both documents count in; lines belong together by their words and their unit.
const _unit = 'pc';

/// Files the Atelier's side of the two into its [orders] to suppliers: sent through the link, nothing of them arrived.
void seedDemoSharedPurchaseOrders(FakePurchaseOrderRepository orders, DateTime now) {
  final seller = orders.suppliers().firstWhere((s) => s.id == demoMemberSupplierId);
  for (final o in const [demoBandOrder, demoCushionOrder]) {
    final sent = addCalendarDays(now, -o.sentDaysAgo);
    orders.orders.add(
      PurchaseOrder(
        id: o.purchaseId,
        reference: '${now.year}-${'${o.number}'.padLeft(4, '0')}',
        supplierId: seller.id,
        supplierName: seller.name,
        state: PurchaseOrderState.sent,
        currency: orders.currency,
        revision: 1,
        createdAt: sent,
        expectedOn: o.wantedOn(now),
        sentAt: sent,
        sentVia: 'print',
        lines: [
          for (final (i, l) in o.lines.indexed)
            PurchaseOrderLine(
              lineNo: i + 1,
              description: l.description,
              quantity: l.quantity.toDouble(),
              unit: _unit,
              unitPriceCents: l.cents,
              vatRatePercent: 20,
            ),
        ],
      ),
    );
  }
}

/// Takes Kessler Conseil's side of the two into its [orders] for its customer [atelier].
void seedDemoSharedSalesOrders(FakeCustomerOrderRepository orders, DateTime now, {required String atelier}) {
  final today = DateTime(now.year, now.month, now.day);
  for (final o in const [demoBandOrder, demoCushionOrder]) {
    final ordered = [for (final l in o.lines) _sold(l, l.quantity, l.cents)];
    final otherwise = [_sold(o.lines.first, o.sold.quantity, o.sold.cents), ...ordered.skip(1)];
    final wanted = o.wantedOn(now), later = addCalendarDays(wanted, o.sold.laterDays);
    final changed = o.changedDaysAgo;
    orders.seedConfirmed(
      demoFreelancerSpaceId,
      id: o.saleId,
      subjectId: atelier,
      lines: changed == null ? otherwise : ordered,
      orderedOn: addCalendarDays(today, -o.confirmedDaysAgo),
      extras: (requestedOn: changed == null ? later : wanted, buyerReference: '', notes: ''),
    );
    if (changed == null) continue;
    orders.seedAmendedLast(
      demoFreelancerSpaceId,
      lines: otherwise,
      requestedOn: later,
      confirmedAt: addCalendarDays(now, -changed),
    );
  }
}

/// [line] as Kessler Conseil sells it: [quantity] pieces at [cents].
StandaloneLine _sold(DemoSharedLine line, int quantity, int cents) => StandaloneLine(
  lineId: line.saleId,
  description: line.description,
  quantity: '$quantity',
  unitCode: 'piece',
  unitLabel: _unit,
  unEceCode: 'C62',
  unitPrice: '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}',
);
