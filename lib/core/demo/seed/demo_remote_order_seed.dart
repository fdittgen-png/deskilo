// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's orders between two servers. To the coffee roaster on another server the reference business has an order in each
// state: on its way, received there, confirmed with a choice, declined, and one to look at. The customer Atelier Lumi, on that
// server too, sent an order whose second line has to be chosen for. What the visitor does here works as on a server; what the
// other side would answer is not played.
import 'package:flutter/foundation.dart';

import '../../../features/money/domain/line_variant.dart';
import '../../../features/money/domain/purchase_order.dart';
import '../../../features/money/domain/remote_link.dart' show RemoteLinkState, RemoteSide;
import '../../../features/money/domain/remote_order.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../../codes/dk_code.dart';
import '../../time/calendar_days.dart';
import '../data/fake_customer_orders.dart';
import '../data/fake_remote_orders.dart';
import '../data/purchase_order_repository.dart';
import '../data/purchases/demo_purchase_rules.dart' show demoRefused;
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../demo_space_orders.dart';
import '../demo_spaces.dart';
import 'demo_remote_link_seed.dart';

/// The description of the line of Atelier Lumi's order that has to be chosen for.
@visibleForTesting
const demoOpenRemoteLine = 'Stoneware cup, grey';

/// How long ago each order went, in days, the newest first.
const _wentDaysAgo = (sending: 0, received: 1, asked: 1, check: 3, declined: 4, confirmed: 9);

final _ordersOf = Expando<FakeRemoteOrders>();

/// The orders of [fixture]'s reference business with other servers, one set for a visit. The purchase orders and the sales
/// order behind them are laid down with it, so it is asked for before the first page is drawn.
FakeRemoteOrders demoRemoteOrders(DemoFixture fixture) => _ordersOf[fixture] ??= _seed(fixture);

/// Lays down the orders and says what each step does to the documents of this side.
FakeRemoteOrders _seed(DemoFixture fixture) {
  final now = fixture.seededAt;
  final purchases = fixture.stores.at(DemoSpaceKey.home).orders;
  final sales = demoCustomerOrders(fixture, DemoSpaceKey.home);
  final asked = _askedByLumi(sales, now);
  final roaster = purchases.suppliers().where((s) => s.id == demoConnectedSupplierId).firstOrNull;
  if (roaster != null) purchases.orders.addAll([for (final n in const [7, 8]) _sent(purchases, n, roaster.name, now)]);

  /// The seeded purchase order with the number [n], which went to the roaster [daysAgo], now in [state].
  RemoteOrder? bought(int n, int daysAgo, RemoteOrderState state, {String because = '', RemoteOrderCheck? reason, RemoteLineChoice? choice}) {
    final order = purchases.orders
        .where((o) => o.supplierId == demoConnectedSupplierId && o.reference.endsWith('-000$n'))
        .firstOrNull;
    if (order == null) return null;
    final lines = _linesOf(order);
    return RemoteOrder(
      id: 'demo-remote-order-$n',
      side: RemoteSide.buyer,
      state: state,
      sentAt: now.subtract(Duration(days: daysAgo)),
      documentId: order.id,
      partyId: order.supplierId,
      business: order.supplierName,
      fingerprint: 'demo-terms-$n',
      reason: reason,
      declinedBecause: because,
      lines: choice == null ? lines : [_chosen(lines.first, choice), ...lines.skip(1)],
      actedAt: now.subtract(Duration(days: daysAgo > 0 ? daysAgo - 1 : 0)),
    );
  }

  return FakeRemoteOrders(
    now: () => now,
    seededFor: demoFirstSpaceId,
    orders: [
      ?bought(7, _wentDaysAgo.sending, RemoteOrderState.sending),
      ?bought(3, _wentDaysAgo.received, RemoteOrderState.received),
      RemoteOrder(
        id: 'demo-remote-order-lumi',
        side: RemoteSide.seller,
        state: RemoteOrderState.open,
        sentAt: now.subtract(Duration(days: _wentDaysAgo.asked)),
        documentId: asked.id,
        partyId: demoConnectedCustomerId,
        business: 'Atelier Lumi',
        fingerprint: 'demo-terms-lumi',
        lines: [
          for (final line in asked.lines)
            RemoteOrderLine(
              id: line.lineId!,
              description: line.description,
              articleCode: line.description == demoOpenRemoteLine ? 'SC-4' : '',
              doubts: line.description == demoOpenRemoteLine ? const [RemoteLineDoubt.noItem] : const [],
            ),
        ],
      ),
      ?bought(8, _wentDaysAgo.check, RemoteOrderState.check, reason: RemoteOrderCheck.answerDoesNotFit),
      ?bought(4, _wentDaysAgo.declined, RemoteOrderState.declined, because: 'We roast this one again in spring.'),
      ?bought(
        5,
        _wentDaysAgo.confirmed,
        RemoteOrderState.confirmed,
        choice: const RemoteLineChoice(asWritten: false, name: 'House blend', variant: '1 kg', code: 'HB-1000'),
      ),
    ],
  )
    ..onSend = (id) async {
      await _connected(fixture, purchases, id);
      final order = purchases.orders.byId(id)!;
      await purchases.markSentByLink(id, order.revision, 'demo-remote-$id-${order.revision}');
      return (partyId: order.supplierId, business: order.supplierName, lines: _linesOf(order));
    }
    ..onBack = ((id) async => purchases.cameBack(id))
    ..onChosen = ((id, line, item, variant) async => sales.chooseItem(demoFirstSpaceId, id, line, itemId: item, variantId: variant))
    ..draftSame = ((id) async => _asAsked((await sales.orderById(demoFirstSpaceId, id)).draft?.lines, asked.lines))
    ..onConfirmed = (id) async {
      final draft = (await sales.orderById(demoFirstSpaceId, id)).draft!;
      await sales.confirm(demoFirstSpaceId, id, revision: draft.revision, version: draft.draftVersion);
    }
    ..onDeclined = ((id) => sales.discardDraft(demoFirstSpaceId, id));
}

/// What the item [itemId] of [names] is called and the variants it has, as the server asks for them when a line is chosen for.
Future<RemoteItemHere?> demoRemoteItem(String itemId, {required Map<String, String> names, required Future<List<LineVariant>> variants}) async {
  final name = names[itemId];
  return name == null ? null : (name: name, variants: {for (final v in await variants) v.id: v.label});
}

/// Refuses as the server when the supplier of [orderId] has no connection that works.
Future<void> _connected(DemoFixture fixture, FakePurchaseOrderRepository purchases, String orderId) async {
  final links = await demoRemoteLinks(fixture, () => fixture.seededAt).of(demoFirstSpaceId);
  final state = links.linkOf(purchases.orders.byId(orderId)?.supplierId ?? '')?.state;
  if (state != RemoteLinkState.active) throw demoRefused(DkCode.dkr18, 'the connection does not work', {'state': state?.name});
}

/// Whether [now] still asks for the articles, the quantities and the prices of [before]; what was chosen for a line is no change.
bool _asAsked(List<StandaloneLine>? now, List<StandaloneLine> before) {
  List<(String, String, String)> terms(List<StandaloneLine> lines) => [for (final l in lines) (l.description, l.quantity, l.unitPrice)];
  return now != null && listEquals(terms(now), terms(before));
}

/// The order Atelier Lumi sent from its server: a draft here, with a line that says enough and one that does not.
({String id, List<StandaloneLine> lines}) _askedByLumi(FakeCustomerOrderRepository sales, DateTime now) => sales.seedAsked(
  demoFirstSpaceId,
  subjectId: demoConnectedCustomerId,
  orderedOn: addCalendarDays(DateTime(now.year, now.month, now.day), -_wentDaysAgo.asked),
  lines: const [
    StandaloneLine(description: 'Linen apron', quantity: '4', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '24'),
    StandaloneLine(description: demoOpenRemoteLine, quantity: '6', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50'),
  ],
);

/// A purchase order that went to the roaster [supplierName] over the connection, with the number [n].
PurchaseOrder _sent(FakePurchaseOrderRepository purchases, int n, String supplierName, DateTime now) {
  final went = now.subtract(Duration(days: n == 7 ? _wentDaysAgo.sending : _wentDaysAgo.check));
  return PurchaseOrder(
    id: 'demo-order-${now.year}-$n',
    reference: '${now.year}-000$n',
    supplierId: demoConnectedSupplierId,
    supplierName: supplierName,
    state: PurchaseOrderState.sent,
    currency: purchases.currency,
    revision: 1,
    createdAt: went,
    sentAt: went,
    sentVia: 'linked',
    lines: [
      PurchaseOrderLine(
        lineNo: 1,
        description: n == 7 ? 'Decaf, whole beans' : 'Espresso, ground',
        quantity: 6,
        unit: 'kg',
        unitPriceCents: 1450,
        vatRatePercent: 20,
      ),
    ],
  );
}

/// The lines of [order] as the other server reads them.
List<RemoteOrderLine> _linesOf(PurchaseOrder order) => [
  for (final l in order.lines) RemoteOrderLine(id: '${l.lineNo}', description: l.description),
];

/// [line] with what the supplier chose for it.
RemoteOrderLine _chosen(RemoteOrderLine line, RemoteLineChoice choice) =>
    RemoteOrderLine(id: line.id, description: line.description, articleCode: line.articleCode, doubts: const [RemoteLineDoubt.severalItems], choice: choice);
