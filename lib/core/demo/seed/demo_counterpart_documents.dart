// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two documents of a shared order in the Demo: the seller's sales order and the buyer's purchase order, read live from
// the stores of their businesses and written there with the businesses' own commands.
import '../../codes/dk_code.dart';
import '../data/demo_orders_domain.dart';
import '../data/demo_workspace_domain.dart';
import '../data/fake_counterpart_changes.dart';
import '../data/fake_counterpart_rows.dart';
import '../data/fake_customer_orders.dart';
import '../data/purchase_order_repository.dart';
import '../demo_fixture.dart';
import '../demo_space_orders.dart';
import '../demo_spaces.dart';
import 'demo_freelancer_seed.dart' show demoBusiness;
import 'purchasing/demo_purchasing_domain.dart';

/// The terms of [lines], their total the sum of the lines.
CounterpartTerms demoSharedTerms(
  String reference,
  String currency,
  List<CounterpartLine> lines, {
  DateTime? validUntil,
  DateTime? wantedOn,
}) => CounterpartTerms(
  reference: reference,
  currency: currency,
  netCents: lines.fold(0, (sum, l) => sum + l.netCents),
  lines: lines,
  validUntil: validUntil,
  wantedOn: wantedOn,
);

/// The rate the linked businesses of the Demo sell under.
const double _sellerVatPercent = 20;

/// The sold [lines] as the other business reads them.
List<CounterpartLine> demoSoldLines(List<StandaloneLine> lines) => [
  for (final l in lines)
    switch ((num.parse(l.unitPrice) * 100).round()) {
      final cents => _pricedLine(
        cents,
        l.grossPrice ? _sellerVatPercent : null,
        (before, withVat) => CounterpartLine(
          id: l.lineId ?? '',
          description: l.description,
          quantity: num.parse(l.quantity),
          unit: l.unitLabel,
          unitPriceCents: before,
          priceWithVat: withVat,
        ),
      ),
    },
];

/// The line [make] builds from the price before VAT and the one with VAT, of the price [cents] that has the VAT of
/// [percent] in it; a price before VAT where that is null.
CounterpartLine _pricedLine(
  int cents,
  double? percent,
  CounterpartLine Function(int before, ({int cents, double percent})? withVat) make,
) => percent == null
    ? make(cents, null)
    : make(lineAmountsFrom(cents, percent: percent, gross: true).netCents, (cents: cents, percent: percent));

/// What the purchase [order] shares; one whose rest was closed stands for what was kept.
CounterpartTerms demoPurchaseTerms(PurchaseOrder order) => demoSharedTerms(
  order.documentNumber ?? order.reference,
  order.currency,
  [
    for (final l in order.lines)
      if (order.state != PurchaseOrderState.closed || !l.receivedQuantity.isZero)
        _pricedLine(
          l.unitPriceCents,
          l.priceGross ? l.vatRatePercent : null,
          (before, withVat) => CounterpartLine(
            id: '${l.lineNo}',
            description: l.text,
            quantity: order.state == PurchaseOrderState.closed
                ? num.parse(l.receivedQuantity.text)
                : _whole(l.quantity),
            unit: l.unit,
            unitPriceCents: before,
            priceWithVat: withVat,
          ),
        ),
  ],
  wantedOn: order.expectedOn,
);

/// A line of [l] for a draft sales order, at the price the terms state.
StandaloneLine demoLineToSell(CounterpartLine l) => StandaloneLine(
  description: l.description,
  quantity: '${l.quantity}',
  unitCode: 'piece',
  unitLabel: l.unit,
  // a price nobody has stated is left to the seller, who writes it before confirming
  unitPrice: l.priced ? _sellerPrice(l).price : '',
  grossPrice: _sellerPrice(l).gross,
);

/// The price of [l] as the seller enters it: with VAT where that is the seller's own rate, else the one before VAT.
({String price, bool gross}) _sellerPrice(CounterpartLine l) => switch (l.priceWithVat) {
  (:final cents, percent: _sellerVatPercent) => (price: _decimal(cents), gross: true),
  _ => (price: _decimal(l.unitPriceCents), gross: false),
};

/// The price a line of the buyer has after [sale]: its own as typed while it is the same, else the seller's, with VAT
/// where the rate is the one of the line; a new line takes the seller's rate with it.
({int cents, bool gross, double? percent}) _buyerPrice(CounterpartLine sale, PurchaseOrderLine? was) {
  if (was != null) {
    final own = _pricedLine(
      was.unitPriceCents,
      was.priceGross ? was.vatRatePercent : null,
      (before, withVat) => CounterpartLine(
        id: '',
        description: '',
        quantity: sale.quantity,
        unitPriceCents: before,
        priceWithVat: withVat,
      ),
    );
    if (sale.samePrice(own)) return (cents: was.unitPriceCents, gross: was.priceGross, percent: was.vatRatePercent);
  }
  final price = sale.priceWithVat;
  return price != null && (was == null || was.vatRatePercent == price.percent)
      ? (cents: price.cents, gross: true, percent: price.percent)
      : (cents: sale.unitPriceCents, gross: false, percent: was?.vatRatePercent);
}

/// [cents] as a price is entered: units and two decimals.
String _decimal(int cents) => '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

/// [quantity] without its decimals where it has none.
num _whole(double quantity) => quantity == quantity.roundToDouble() ? quantity.round() : quantity;

/// The calendar day of [at].
DateTime? _day(DateTime? at) => at == null ? null : DateTime(at.year, at.month, at.day);

/// The documents of the Demo's shared orders.
class DemoSharedDocuments implements SharedOrderDocuments {
  DemoSharedDocuments(this._fixture);

  final DemoFixture _fixture;

  /// The sales orders of the seller of [row].
  FakeCustomerOrderRepository _sales(SharedOrderRow row) => demoCustomerOrders(_fixture, DemoSpaceKey.of(row.seller));

  /// The purchase orders of the buyer of [row].
  FakePurchaseOrderRepository _purchases(SharedOrderRow row) =>
      _fixture.stores.at(DemoSpaceKey.of(row.buyer)).orders;

  /// The seller's order of [row]; null while there is none. The one made from the accepted quote becomes its document.
  Future<CustomerOrder?> _sale(SharedOrderRow row) async {
    final quote = row.documents[CounterpartKind.quote];
    if (row.documents[CounterpartKind.salesOrder] == null && quote != null) {
      if (_sales(row).orderOfQuote(row.seller, quote)?.id case final id?) {
        row.documents[CounterpartKind.salesOrder] = id;
      }
    }
    final id = row.documents[CounterpartKind.salesOrder];
    // a draft that was discarded is gone
    if (id == null || _sales(row).customerOf(row.seller, id) == null) return null;
    return _sales(row).orderById(row.seller, id);
  }

  /// The buyer's order of [row]; null while there is none.
  PurchaseOrder? _purchase(SharedOrderRow row) =>
      _purchases(row).orders.byId(row.documents[CounterpartKind.purchaseOrder]);

  /// Whether the buyer of [row] has an order from it that it did not cancel.
  bool buyerHoldsOrder(SharedOrderRow row) => switch (_purchase(row)?.state) {
    null || PurchaseOrderState.cancelled => false,
    _ => true,
  };

  /// The currency [order] is in: its own, or the seller's.
  String _currencyOf(SharedOrderRow row, CustomerOrder order) =>
      order.current?.header.currency ?? demoBusiness(_fixture, row.seller).currencyCode;

  @override
  Future<bool> runs(String workspaceId) async => effectiveFeatures(
    resolveEnabledFeatures(demoBusiness(_fixture, workspaceId).featureFlags),
  ).contains(WorkspaceFeature.interWorkspaceOrders);

  @override
  Future<SharedStatement> stated(SharedOrderRow row, CounterpartSide side) async {
    const none = (state: CounterpartDocumentState.none, terms: null, revision: -1);
    if (side == CounterpartSide.buyer) {
      final order = _purchase(row);
      if (order == null) return none;
      final state = switch (order.state) {
        PurchaseOrderState.draft => CounterpartDocumentState.draft,
        PurchaseOrderState.cancelled => CounterpartDocumentState.cancelled,
        _ => CounterpartDocumentState.stands,
      };
      final terms = demoPurchaseTerms(order);
      return (
        state: state,
        terms: termsWith(terms, terms.lines, wantedOn: _day(terms.wantedOn)),
        revision: order.revision,
      );
    }
    final order = await _sale(row);
    if (order == null) return none;
    final now = order.current;
    final state = switch (order.status) {
      OrderStatus.draft => CounterpartDocumentState.draft,
      OrderStatus.cancelled => CounterpartDocumentState.cancelled,
      _ => CounterpartDocumentState.stands,
    };
    if (now == null) return (state: state, terms: null, revision: 0);
    return (
      state: state,
      terms: demoSharedTerms(
        order.reference ?? '',
        _currencyOf(row, order),
        demoSoldLines(now.lines),
        wantedOn: _day(now.requestedOn),
      ),
      revision: now.revision,
    );
  }

  /// The bill that charges line [lineNo] of [order]; empty for none. One that waits or is approved charges every line but
  /// those an agreed change added since.
  String _billOf(SharedOrderRow row, PurchaseOrder order, int lineNo) {
    final orders = _purchases(row);
    return orders.orderBills
            ?.call(orders.billOrders, order.id)
            .where((b) => !b.credit && (b.pending || b.approved))
            .where((b) => !(row.billsBefore[lineNo]?.contains(b.id) ?? false))
            .firstOrNull
            ?.reference ??
        '';
  }

  @override
  Future<SharedPurchase?> purchase(SharedOrderRow row) async {
    final order = _purchase(row);
    if (order == null) return null;
    return (
      open: order.state == PurchaseOrderState.sent || order.state == PurchaseOrderState.partlyReceived,
      revision: order.revision,
      lines: {
        for (final l in order.lines)
          '${l.lineNo}': (
            lineNo: l.lineNo,
            arrived: num.parse((l.receivedQuantity + l.refusedForGood).text),
            bill: _billOf(row, order, l.lineNo),
          ),
      },
    );
  }

  /// The buyer's line [lineNo] as [sale] states it. What the buyer had there ([was]) keeps its item, its variant and what arrived;
  /// where it is an [other] thing by its words, neither the item nor the variant stays.
  PurchaseOrderLine _agreedLine(int lineNo, CounterpartLine sale, PurchaseOrderLine? was, {required bool other}) =>
      PurchaseOrderLine(
        lineNo: lineNo,
        serviceId: other ? null : was?.serviceId,
        // the same words are the same variant, and the line goes on saying it beside its text
        variantId: other ? null : was?.variantId,
        variant: other ? '' : was?.variant ?? '',
        description: other ? sale.description : was?.description ?? sale.description,
        quantity: sale.quantity.toDouble(),
        unit: sale.unit,
        unitPriceCents: _buyerPrice(sale, was).cents,
        priceGross: _buyerPrice(sale, was).gross,
        vatRatePercent: _buyerPrice(sale, was).percent,
        vatRateId: was?.vatRateId,
        sellerShipsOn: was?.sellerShipsOn,
        receivedQuantity: was?.receivedQuantity,
        rejectedQuantity: was?.rejectedQuantity,
        replacedQuantity: was?.replacedQuantity,
      );

  @override
  Future<SharedOrderHold?> intoPurchaseOrder(SharedOrderRow row, CounterpartTerms terms) async {
    SharedOrderHold held(CounterpartSyncReason reason, [int? line, String bill = '']) =>
        (reason: reason, line: line, bill: bill);
    final order = _purchase(row);
    switch (order?.state) {
      case null || PurchaseOrderState.cancelled:
        return held(CounterpartSyncReason.cancelled);
      case PurchaseOrderState.received:
        return held(CounterpartSyncReason.received);
      case PurchaseOrderState.closed:
        return held(CounterpartSyncReason.closed);
      case _ when order!.currency != terms.currency:
        return held(CounterpartSyncReason.currency);
      default:
    }
    final had = {for (final l in order.lines) '${l.lineNo}': l};
    final bills = {...?_purchases(row).orderBills?.call(_purchases(row).billOrders, order.id).map((b) => b.id)};
    var next = order.lines.fold(0, (most, l) => l.lineNo > most ? l.lineNo : most) + 1;
    final lines = <PurchaseOrderLine>[], matches = <String, String>{}, added = <int>[];
    for (final (:sale, :purchase) in pairedLines(row.matches, terms, demoPurchaseTerms(order))) {
      final was = had[purchase?.id];
      final other = sale == null || purchase == null || !sameWords(sale, purchase);
      if (was != null) {
        final arrived = num.parse((was.receivedQuantity + was.refusedForGood).text);
        if (arrived > 0 && (other || sale.quantity < arrived)) return held(CounterpartSyncReason.received, was.lineNo);
        final bill = _billOf(row, order, was.lineNo);
        if (bill.isNotEmpty &&
            (other || sale.quantity < was.quantity || !sale.samePrice(purchase))) {
          return held(CounterpartSyncReason.billed, was.lineNo, bill);
        }
      }
      if (sale == null) continue;
      if (was == null) added.add(next);
      final lineNo = was?.lineNo ?? next++;
      matches[sale.id] = '$lineNo';
      lines.add(_agreedLine(lineNo, sale, was, other: other));
    }
    _purchases(row).agreed(order.id, lines..sort((a, b) => a.lineNo.compareTo(b.lineNo)), expectedOn: terms.wantedOn);
    row.matches = matches;
    for (final no in added) {
      row.billsBefore[no] = bills;
    }
    return null;
  }

  @override
  Future<bool> hasSalesDraft(SharedOrderRow row) async => (await _sale(row))?.draft != null;

  @override
  Future<void> intoSalesDraft(SharedOrderRow row, CounterpartTerms terms, String requestId) async {
    final order = await _sale(row);
    if (order == null) throw counterpartRefusal(DkCode.dkq20, 'no_order');
    if (order.draft != null) throw counterpartRefusal(DkCode.dkq20, 'draft_open');
    if (order.status != OrderStatus.confirmed || order.closed != null) {
      throw counterpartRefusal(DkCode.dkq20, 'not_open');
    }
    if (terms.currency != _currencyOf(row, order)) throw counterpartRefusal(DkCode.dkq19, 'currency');
    final now = order.current!;
    final own = {for (final l in now.lines) l.lineId: l};
    final said = demoSharedTerms('', terms.currency, demoSoldLines(now.lines));
    final sold = {
      for (final p in pairedLines(row.matches, said, terms))
        if (p.purchase case final wanted?) wanted.id: p.sale,
    };
    final sales = _sales(row);
    final amended = await sales.amend(row.seller, order.id);
    try {
      final wanted = terms.wantedOn;
      final inReach =
          wanted != null &&
          !wanted.isBefore(_day(now.orderedOn)!) &&
          wanted.difference(_day(now.orderedOn)!).inDays <= 366;
      await sales.saveDraft(
        row.seller,
        orderId: order.id,
        expectedVersion: amended.version,
        input: OrderDraftInput(
          subjectId: order.subjectId,
          requestId: requestId,
          header: now.header,
          orderedOn: now.orderedOn,
          requestedOn: inReach ? wanted : null,
          buyerReference: now.buyerReference,
          notes: now.notes,
          lines: [
            for (final l in terms.lines)
              switch (own[sold[l.id]?.id]) {
                null => demoLineToSell(l),
                // a line the order has keeps all of its own but the quantity, and the price where another one is stated
                final kept when sameWords(sold[l.id]!, l) => kept.copyWith(
                  quantity: '${l.quantity}',
                  unitPrice: l.priced && !l.samePrice(sold[l.id]!) ? _sellerPrice(l).price : null,
                  grossPrice: l.priced && !l.samePrice(sold[l.id]!) ? _sellerPrice(l).gross : null,
                ),
                final kept => kept.copyWith(
                  description: l.description,
                  quantity: '${l.quantity}',
                  unitPrice: l.priced ? _sellerPrice(l).price : null,
                  grossPrice: l.priced ? _sellerPrice(l).gross : null,
                ),
              },
          ],
        ),
      );
    } on Object {
      // nothing was taken: the order has no open change of it
      await sales.discardDraft(row.seller, order.id);
      rethrow;
    }
  }

  @override
  Future<CounterpartSyncReason?> cancel(
    SharedOrderRow row,
    CounterpartSide side,
    String reason,
    String requestId,
  ) async {
    if (side == CounterpartSide.buyer) {
      final order = _purchase(row);
      switch (order?.state) {
        case null || PurchaseOrderState.cancelled:
          return null;
        case PurchaseOrderState.received:
          return CounterpartSyncReason.received;
        case PurchaseOrderState.closed:
          return CounterpartSyncReason.closed;
        default:
      }
      final why = reason.isEmpty ? row.versions.last.terms.reference : reason;
      await _purchases(row).cancel(row.buyer, order!.id, order.revision, why.isEmpty ? '-' : why, requestId);
      return null;
    }
    final order = await _sale(row);
    if (order == null || order.status == OrderStatus.cancelled) return null;
    if (order.status == OrderStatus.draft) {
      await _sales(row).discardDraft(row.seller, order.id);
      return null;
    }
    if (order.status == OrderStatus.invoiced) return CounterpartSyncReason.invoiced;
    if (order.delivery?.lines.any((l) => !l.delivered.isZero) ?? false) return CounterpartSyncReason.delivered;
    await _sales(row).cancel(row.seller, order.id, reason: reason);
    return null;
  }
}
