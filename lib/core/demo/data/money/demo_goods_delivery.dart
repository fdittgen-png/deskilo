// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the Demo's goods deliveries, as deliver_goods_v1 keeps them (1068): a delivery takes a goods line of an
// issued invoice out of the business's store, never more than is left of the line; the same request answers the same
// delivery. In the Demo a delivery is made from an invoice; a quote's goods are delivered once it is invoiced. With
// goods deliveries on, the Demo's invoice takes nothing out at its issue, and a credit gives back no more than was
// delivered ([demoDeliveringCommands]).
// #4623 SO5 -- an order delivers too: its lines in force come from the space's orders ([DemoGoodsDelivery.orderLines]),
// and its goods leave the store on the delivery, before any invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../../demo_table.dart';
import '../demo_document_handover.dart' show demoAddressJson;
import '../demo_money.dart';
import '../demo_order_delivery.dart';
import '../demo_orders_domain.dart' show CustomerItemCode, DocumentHandover, HandoverAddress, OrderDelivery;
import '../demo_stock_ledger.dart' show DemoPromisedLine;
import '../demo_stock_reversals.dart';
import '../fake_customer_orders.dart' show DemoOrderLines, DemoOrderedLines;
import 'demo_deliveries_domain.dart';
import 'demo_delivery_store.dart';
import 'demo_frozen_terms.dart' show DemoNamedTerms;
import 'demo_goods_going_again.dart';
import 'demo_unit_codes.dart';

class DemoGoodsDelivery implements GoodsDeliveryPort {
  DemoGoodsDelivery(this._money, this._goods, this._now);

  final DemoMoney _money;
  final DemoInvoiceGoods? Function() _goods;
  final DateTime Function() _now;

  final _made = DemoTable<({String sourceId, GoodsDelivery delivery})>((m) => m.delivery.id);

  /// What left on each line of a document, by the document.
  final Map<String, Map<String, List<DeliveredGoods>>> _left = {};

  /// The customer's codes on the units delivered.
  final _unitCodes = DemoUnitCodes();

  /// Whom an order is for; null for an order this Demo does not hold.
  String? Function(String workspaceId, String orderId) orderCustomer = (_, _) => null;

  /// The code a customer has for the article of a line; it says whether each unit bears one too. Unset, nobody has any.
  CustomerItemCode? Function(String customerId, DemoDeliveryLine line) customerCode = (_, _) => null;

  /// The stock the deliveries take from; unset, nothing is followed and goods leave the main store.
  DemoDeliveryStore? store;

  /// Follows the goods in [stock] from now on, and answers the [returns] of the business.
  void follow(DemoDeliveryStore stock, DemoStockReversals returns) {
    store = stock;
    final going = DemoGoodsGoingAgain(this, stock);
    returns.goodsGoAgain(may: going.may, room: going.room, together: going.together);
  }

  /// Whether an order still takes goods, or why not: its rest is closed, or it is cancelled. Unset, every one does.
  ({bool closed, bool cancelled}) Function(String orderId) orderStands = (_) => (closed: false, cancelled: false);

  /// What the linked buyer of an order was told of a line, and what it accepted; unset, there is none.
  DemoBuyerTold Function(String orderId, String lineId) buyerTold = (_, _) => null;

  /// The document the delivery [deliveryId] was made from and the order behind it.
  ({String source, String order})? _documentOf(String deliveryId) => switch (_made.byId(deliveryId)) {
    final m? => (source: m.sourceId, order: orderBehind(m.sourceId) ?? m.sourceId),
    null => null,
  };

  /// Whether nothing of the document [sourceId] counts any more: its order is cancelled, or the invoice is void.
  bool _cancelled(String sourceId) =>
      orderStands(orderBehind(sourceId) ?? sourceId).cancelled ||
      _money.invoices.any((i) => i.isVoided && (i.id == sourceId || orderBehind(i.id) == sourceId));

  /// Whether goods can still leave on the document of [deliveryId].
  bool takesGoods(String deliveryId) => switch (_documentOf(deliveryId)) {
    final d? => !_cancelled(d.source) && !orderStands(d.order).closed,
    null => false,
  };

  /// The document of [deliveryId], where nothing cancelled it: the order behind it, closed or not, or its invoice.
  String? openDocumentOf(String deliveryId) => switch (_documentOf(deliveryId)) {
    final d? when !_cancelled(d.source) => d.order,
    _ => null,
  };

  /// Whether the document of [deliveryId] names the pieces of its line [lineId].
  bool namesPieces(String deliveryId, String lineId) => switch (_documentOf(deliveryId)) {
    // an invoice made of no order names none
    final d? when _orderSpace != null && !_money.invoices.any((i) => i.id == d.order) =>
      orderLines(_orderSpace!, d.order)
        .any((l) => l.lineId == lineId && l.pieceTags.isNotEmpty),
    _ => false,
  };

  /// The business whose orders deliver here, as the last delivery named it.
  String? _orderSpace;

  /// What the linked buyer was told of the line [lineId] of [deliveryId], and what it accepted.
  DemoBuyerTold toldOf(String deliveryId, String lineId) => switch (_documentOf(deliveryId)) {
    final d? => buyerTold(d.order, lineId),
    null => null,
  };

  /// How much of the line [lineId] left on [deliveryId].
  ExactQuantity quantityOf(String deliveryId, String lineId) =>
      _made.byId(deliveryId)?.delivery.lines[lineId] ?? ExactQuantity.zero;

  /// How much of the line [lineId] is back to go again on the other deliveries of the document of [deliveryId].
  ExactQuantity againBeside(String deliveryId, String lineId) {
    final order = _documentOf(deliveryId)?.order;
    return [
      for (final m in _made)
        if (m.delivery.id != deliveryId && _documentOf(m.delivery.id)?.order == order)
          _againOf(m)[lineId] ?? ExactQuantity.zero,
    ].fold(ExactQuantity.zero, (a, b) => a + b);
  }

  /// What of each line of the delivery [m] is back to be sent again; none once its document is cancelled.
  Map<String, ExactQuantity> _againOf(({String sourceId, GoodsDelivery delivery}) m) =>
      _cancelled(m.sourceId) ? const {} : store?.againOf(m.delivery.id, m.delivery.lines) ?? const {};

  /// The delivery [m] as the page of its document reads it: with what goes again and the movements it left with.
  GoodsDelivery _read(({String sourceId, GoodsDelivery delivery}) m) => GoodsDelivery(
    id: m.delivery.id,
    deliveredAt: m.delivery.deliveredAt,
    deliveredOn: m.delivery.deliveredOn,
    lines: m.delivery.lines,
    handover: m.delivery.handover,
    carriage: m.delivery.carriage,
    again: _againOf(m),
    movements: store?.movementsOf(m.delivery.id) ?? const [],
  );

  /// The first day a delivery of an order may say: the one it was confirmed on.
  DateTime? Function(String workspaceId, String orderId) orderSince = (_, _) => null;

  /// #4623 SO5 -- the lines of an order's revision in force (empty: an order this Demo does not hold).
  DemoOrderLines orderLines = (_, _) => const [];

  /// What an order delivered and what is left, with the stops its next delivery is held to; unset, nothing is stopped.
  OrderDelivery? Function(String workspaceId, String orderId) orderDelivery = (_, _) => null;

  /// How the goods of an order, or of the order an invoice was made from, change hands and where each line goes.
  ({DocumentHandover handover, Map<String, HandoverAddress> to})? Function(String workspaceId, String id) destinations =
      (_, _) => null;

  /// Told when the delivery [deliveryId] of [orderId] was made.
  void Function(String orderId, String deliveryId, DateTime at) onDelivered = (_, _, _) {};

  /// Told when the carrier of the delivery [deliveryId] of [orderId] was said.
  void Function(String orderId, String deliveryId) onTracked = (_, _) {};

  /// Told when something left or somebody said who carries it: a linked customer reads it. Unset, nobody is told.
  Future<void> Function()? onShipped;

  /// The deliveries of the documents [sourceIds], the first one first, and how much of each line of one came back since.
  List<({GoodsDelivery delivery, Map<String, ExactQuantity> back})> shippedOf(Set<String> sourceIds) {
    final made = [
      for (final m in _made)
        if (sourceIds.contains(m.sourceId)) _read(m),
    ]..sort((a, b) => a.deliveredAt.compareTo(b.deliveredAt));
    return [for (final d in made) (delivery: d, back: store?.backOf(d.id, d.lines) ?? const {})];
  }

  /// Lays down the delivery [id] of [orderId] as it was made [at], before the Demo opened, by a business that keeps no
  /// stock: nothing moves.
  void seedOrderDelivery(
    String workspaceId,
    String orderId,
    Map<String, ExactQuantity> lines, {
    required String id,
    required DateTime at,
    required DeliveryCarriage carriage,
  }) {
    _made.add((
      sourceId: orderId,
      delivery: GoodsDelivery(
        id: id,
        deliveredAt: at,
        deliveredOn: DateTime(at.year, at.month, at.day),
        lines: lines,
        handover: _went(workspaceId, orderId, lines.keys),
        carriage: carriage,
      ),
    ));
    onDelivered(orderId, id, at);
  }

  /// How the goods of [lines] change hands from the document [id] and the one address they go to, as a delivery keeps it.
  DocumentHandover _went(String workspaceId, String id, Iterable<String> lines) {
    final said = destinations(workspaceId, id);
    if (said == null) return const DocumentHandover();
    return DocumentHandover.of({
      DocumentHandover.modeKey: said.handover.modeWord,
      if (said.to[lines.first] case final to?)
        DocumentHandover.addressesKey: {'delivery': demoAddressJson(to)},
    });
  }

  final Map<String, DeliveryMade> _requests = {};

  /// The order an invoice was made of, whose deliveries are the invoice's too. Unset, an invoice has its own only.
  String? Function(String invoiceId) orderBehind = (_) => null;

  /// The invoice made of an order; null while there is none.
  String? invoiceOf(String orderId) => _money.invoices
      .where((i) => !i.isVoided && i.creditOfInvoiceId == null && orderBehind(i.id) == orderId)
      .firstOrNull
      ?.id;

  /// What the deliveries of [invoiceId], and of the order it was made of, took out of [lineId].
  ExactQuantity deliveredOf(String invoiceId, String lineId) => _made
      .where((m) => m.sourceId == invoiceId || m.sourceId == orderBehind(invoiceId))
      .map((m) => (m.delivery.lines[lineId] ?? ExactQuantity.zero) - (_againOf(m)[lineId] ?? ExactQuantity.zero))
      .fold(ExactQuantity.zero, (a, b) => a + b);

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => [
    for (final m in _made)
      if (m.sourceId == sourceId) _read(m),
  ];

  /// What the deliveries of [orderId] and of its invoice [invoiceId] took out of each line, less what is sent again.
  Map<String, ExactQuantity> takenOf(String orderId, String? invoiceId) {
    final taken = <String, ExactQuantity>{};
    for (final m in _made) {
      if (m.sourceId != orderId && m.sourceId != invoiceId) continue;
      final again = _againOf(m);
      for (final MapEntry(:key, :value) in m.delivery.lines.entries) {
        taken[key] = (taken[key] ?? ExactQuantity.zero) + value - (again[key] ?? ExactQuantity.zero);
      }
    }
    return taken;
  }

  /// How much of each goods line of [invoiceId] was credited before it left, as goods_credited_ahead says it: what is credited
  /// comes first from the pieces that came back, then from the ones that never left. None for a document without an invoice.
  Map<String, ExactQuantity> creditedAhead(String? invoiceId) {
    final invoice = _money.invoices.where((i) => i.id == invoiceId && !i.isVoided).firstOrNull;
    final stock = store;
    if (invoice == null || stock == null) return const {};
    final order = orderBehind(invoice.id);
    final made = [for (final m in _made) if (m.sourceId == invoice.id || m.sourceId == order) m];
    final ahead = <String, ExactQuantity>{};
    for (final line in goodsLinesOf(invoice.lines)) {
      final credited = _creditedOf(invoice.id, line.lineId, stock);
      if (credited.isZero) continue;
      ExactQuantity of(Iterable<Map<String, ExactQuantity>?> parts) =>
          _sum([for (final part in parts) part?[line.lineId] ?? ExactQuantity.zero]);
      final some = _neverLeft(
        sold: line.quantity,
        credited: credited,
        sent: of([for (final m in made) m.delivery.lines]),
        again: of([for (final m in made) _againOf(m)]),
        back: of([for (final m in made) stock.backOf(m.delivery.id, m.delivery.lines)]),
      );
      if (some > ExactQuantity.zero) ahead[line.lineId] = some;
    }
    return ahead;
  }

  /// How much of the line [lineId] of [invoiceId] its credit notes took off the goods, as [stock] knows them.
  ExactQuantity _creditedOf(String invoiceId, String lineId, DemoDeliveryStore stock) => _sum([
    for (final note in _money.invoices)
      if (note.creditOfInvoiceId == invoiceId && !note.isVoided && stock.creditTakes(note.id))
        for (final line in note.lines)
          if (line.commercial case final CommercialLineV1 entry when entry.creditsLineId == lineId)
            ExactQuantity.parse(entry.quantity.text),
  ]);

  /// Of the [credited] pieces of a line of [sold], how many never left: the ones that came [back] for good are credited
  /// first, then the ones of [sent] that lie here to go [again], and only then these.
  static ExactQuantity _neverLeft({
    required ExactQuantity sold,
    required ExactQuantity credited,
    required ExactQuantity sent,
    required ExactQuantity again,
    required ExactQuantity back,
  }) {
    final missing = sold - (sent - again);
    final open = missing.isNegative ? ExactQuantity.zero : _least(again, missing);
    return _least(credited - (back - again), missing - open);
  }

  static ExactQuantity _sum(Iterable<ExactQuantity> all) => all.fold(ExactQuantity.zero, (a, b) => a + b);
  static ExactQuantity _least(ExactQuantity a, ExactQuantity b) => a < b ? a : b;

  /// What is left to deliver of each goods line of [orderId], [entered] as its revision in force; what its invoice
  /// [invoiceId] delivered counts too.
  List<DemoPromisedLine> leftOf(String orderId, DemoOrderedLines entered, {String? invoiceId}) {
    final made = [for (final m in _made) if (m.sourceId == orderId || m.sourceId == invoiceId) _read(m)];
    final items = {for (final l in entered) l.lineId: l};
    return [
      for (final open in deliverableLines(goodsLinesOfQuote(entered), made, creditedAhead(invoiceId)))
        if (items[open.lineId]?.itemId case final item? when open.left > ExactQuantity.zero)
          (itemId: item, unit: items[open.lineId]!.unitCode, left: open.left),
    ];
  }

  /// The seed's delivery: [quantity] of [invoiceId]'s one goods line.
  Future<DeliveryMade> deliverInvoiceGoods(
    String workspaceId,
    String invoiceId,
    String quantity, {
    required String requestId,
  }) {
    final invoice = _money.invoices.firstWhere((i) => i.id == invoiceId);
    return deliver(
      workspaceId,
      GoodsDeliverySource.invoice,
      invoiceId,
      lines: {goodsLinesOf(invoice.lines).single.lineId: ExactQuantity.parse(quantity)},
      requestId: requestId,
    );
  }

  /// #4623 SO5 -- the seed's delivery of [orderId]'s goods on [at]: the [quantities] by line description, or without any all of them.
  Future<DeliveryMade> deliverOrderGoods(
    String workspaceId,
    String orderId, {
    Map<String, String> quantities = const {},
    required String requestId,
    required DateTime at,
  }) {
    final goods = goodsLinesOfQuote(orderLines(workspaceId, orderId));
    final sent = {
      for (final l in goods)
        if (quantities.isEmpty || quantities.containsKey(l.label))
          l.lineId: switch (quantities[l.label]) { final part? => ExactQuantity.parse(part), null => l.quantity },
    };
    // what the seed delivers left before the customer asked for a code on each unit
    return _deliverOrder(workspaceId, orderId, sent, requestId: requestId, at: at);
  }

  /// Delivers [lines] of an order, as [extras] names them; without extras it is the seed that delivers, before the customer
  /// asked for a code on each unit.
  Future<DeliveryMade> _deliverOrder(
    String workspaceId,
    String orderId,
    Map<String, ExactQuantity> lines, {
    required String requestId,
    required DateTime at,
    DeliveryExtras? extras,
  }) async {
    // a request said again delivers nothing twice: a switch of persona seeds the same business a second time
    if (_requests[requestId] case final made?) return DeliveryMade(deliveryId: made.deliveryId, replayed: true);
    _orderSpace = workspaceId;
    final entered = orderLines(workspaceId, orderId);
    final made = await deliveries(workspaceId, GoodsDeliverySource.order, orderId);
    final open = deliverableLines(goodsLinesOfQuote(entered), made, creditedAhead(invoiceOf(orderId)));
    if (open.isEmpty || lines.isEmpty) throw _refused(DkCode.dkj02);
    final sold = <({String itemId, ExactQuantity quantity})>[];
    for (final MapEntry(:key, :value) in lines.entries) {
      final line = open.where((l) => l.lineId == key).firstOrNull;
      if (line == null || value.isZero || value.isNegative) throw _refused(DkCode.dkj02);
      if (value > line.left) throw _refused(DkCode.dkj03);
      final entry = entered.firstWhere((l) => l.lineId == key);
      if (entry.itemId case final item?) {
        final out = _goods()?.inInventoryUnit(item, entry.unitCode, value) ?? value;
        sold.add((itemId: item, quantity: out));
      }
    }
    final asked = extras == null
        ? const <String, UnitCodesAsked>{}
        : _unitCodesAsked(workspaceId, GoodsDeliverySource.order, orderId);
    final named = extras ?? const DeliveryExtras();
    final codes = DemoUnitCodes.check(lines, named.unitCodes, asked);
    final id = 'demo-delivery-${_made.length + 1}';
    if (sold.isNotEmpty) {
      await _take(
        workspaceId,
        (id: id, source: GoodsDeliverySource.order, sourceId: orderId),
        lines,
        named,
        causes: {'goods_delivery': id},
        otherwise: (goods) => goods.sellOnDelivery(id, sold),
      );
    }
    _made.add((
      sourceId: orderId,
      delivery: GoodsDelivery(
        id: id,
        deliveredAt: at,
        deliveredOn: named.day ?? DateTime(at.year, at.month, at.day),
        lines: Map.of(lines),
        handover: _went(workspaceId, orderId, lines.keys),
      ),
    ));
    _unitCodes.keep(orderId, id, named.day ?? DateTime(at.year, at.month, at.day), codes);
    onDelivered(orderId, id, at);
    _requests[requestId] = DeliveryMade(deliveryId: id, replayed: false);
    await onShipped?.call();
    return _requests[requestId]!;
  }

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    if (_requests[requestId] case final made?) {
      return DeliveryMade(deliveryId: made.deliveryId, replayed: true);
    }
    _checkDay(extras.day, since: _sinceOf(workspaceId, source, sourceId));
    final to = destinations(workspaceId, sourceId)?.to ?? const <String, HandoverAddress>{};
    if (source == GoodsDeliverySource.order) {
      if (demoDeliveryStopped(orderDelivery(workspaceId, sourceId), lines, to) case final code?) throw _refused(code);
      return _deliverOrder(workspaceId, sourceId, lines, requestId: requestId, at: _now(), extras: extras);
    }
    final invoice = source == GoodsDeliverySource.invoice
        ? _money.invoices.where((i) => i.id == sourceId && !i.isVoided).firstOrNull
        : null;
    if (invoice == null || lines.isEmpty) throw _refused(DkCode.dkj02);
    if (demoDeliveryStopped(null, lines, to) case final code?) throw _refused(code);
    final made = await deliveries(workspaceId, source, sourceId);
    final open = deliverableLines(goodsLinesOf(invoice.lines), made, creditedAhead(invoice.id));
    final sold = <({int n, String itemId, ExactQuantity quantity})>[];
    for (final MapEntry(:key, :value) in lines.entries) {
      final line = open.where((l) => l.lineId == key).firstOrNull;
      if (line == null || value.isZero || value.isNegative) throw _refused(DkCode.dkj02);
      if (value > line.left) throw _refused(DkCode.dkj03);
      // the item the line sells, as its draft named it; the store counts its inventory unit, as the issue did
      final item = _money.standaloneInvoiceCommands.goodsLineOf(invoice.id, key);
      if (item != null) {
        final out = _goods()?.inInventoryUnit(item.itemId, item.unitCode, value) ?? value;
        sold.add((n: _lineNumber(invoice, key), itemId: item.itemId, quantity: out));
      }
    }
    final codes = DemoUnitCodes.check(lines, extras.unitCodes, _unitCodesAsked(workspaceId, source, sourceId));
    final id = 'demo-delivery-${_made.length + 1}';
    if (sold.isNotEmpty) {
      await _take(
        workspaceId,
        (id: id, source: source, sourceId: sourceId),
        lines,
        extras,
        causes: {'invoice': invoice.id},
        otherwise: (goods) => goods.sellOnInvoice(invoice.id, sold),
      );
    }
    _made.add((
      sourceId: sourceId,
      delivery: GoodsDelivery(
        id: id,
        deliveredAt: _now(),
        deliveredOn: extras.day ?? _today,
        lines: Map.of(lines),
        handover: _went(workspaceId, sourceId, lines.keys),
      ),
    ));
    _unitCodes.keep(sourceId, id, extras.day ?? _today, codes);
    _requests[requestId] = DeliveryMade(deliveryId: id, replayed: false);
    await onShipped?.call();
    return _requests[requestId]!;
  }

  /// The day of the Demo's own clock.
  DateTime get _today => switch (_now()) { final now => DateTime(now.year, now.month, now.day) };

  /// The first day a delivery from the document may say; null when the Demo knows none.
  DateTime? _sinceOf(String workspaceId, GoodsDeliverySource source, String sourceId) {
    final at = switch (source) {
      GoodsDeliverySource.order => orderSince(workspaceId, sourceId),
      GoodsDeliverySource.invoice => _money.invoices.where((i) => i.id == sourceId).firstOrNull?.issuedAt,
      GoodsDeliverySource.quote => null,
    };
    return at == null ? null : DateTime(at.year, at.month, at.day);
  }

  /// Refuses a [day] still to come or before [since].
  void _checkDay(DateTime? day, {required DateTime? since}) {
    if (day == null) return;
    final future = day.isAfter(_today);
    if (!future && !(since != null && day.isBefore(since))) return;
    throw demoDeliveryRefused(DkCode.dkj12, {
      'day': '$day'.substring(0, 10),
      'reason': future ? 'future' : 'before',
      if (since != null) 'since': '$since'.substring(0, 10),
    });
  }

  /// The goods lines of a document that sell an item, as the stock reads them.
  List<DemoDeliveryLine> _stockLines(String workspaceId, GoodsDeliverySource source, String sourceId) {
    if (source == GoodsDeliverySource.order) {
      return [
        for (final l in orderLines(workspaceId, sourceId))
          if ((l.lineId, l.itemId) case (final id?, final item?))
            (lineId: id, itemId: item, unit: l.unitCode, variantId: l.variantId, named: l.pieceTags),
      ];
    }
    final invoice = _money.invoices.where((i) => i.id == sourceId).firstOrNull;
    return [
      for (final l in goodsLinesOf(invoice?.lines ?? const []))
        if (_money.standaloneInvoiceCommands.goodsLineOf(sourceId, l.lineId) case final item?)
          (lineId: l.lineId, itemId: item.itemId, unit: item.unitCode, variantId: null, named: const <String>[]),
    ];
  }

  /// The lines of a document whose units bear the customer's codes, as the customer's code for the line says it today:
  /// counted in the unit that code is on, else in the item's own.
  Map<String, UnitCodesAsked> _unitCodesAsked(String workspaceId, GoodsDeliverySource source, String sourceId) {
    final customer = source == GoodsDeliverySource.order
        ? orderCustomer(workspaceId, sourceId)
        : _money.invoices.where((i) => i.id == sourceId).firstOrNull?.memberId;
    if (customer == null) return const {};
    final one = ExactQuantity.parse('1');
    return {
      for (final l in _stockLines(workspaceId, source, sourceId))
        if (customerCode(customer, l) case CustomerItemCode(perUnit: true, :final unit, :final article))
          l.lineId: UnitCodesAsked(
            codesPerUnit: unit != null ? one : _goods()?.inInventoryUnit(l.itemId, l.unit, one) ?? one,
            unit: unit ?? article.unit ?? '',
          ),
    };
  }

  /// Lets the goods of [lines] leave on the delivery [made] from its document and keeps what left; [otherwise] sells them
  /// where no stock follows them.
  Future<void> _take(
    String workspaceId,
    ({String id, GoodsDeliverySource source, String sourceId}) made,
    Map<String, ExactQuantity> lines,
    DeliveryExtras extras, {
    required Map<String, String> causes,
    required Future<void> Function(DemoInvoiceGoods goods) otherwise,
  }) async {
    final stock = store;
    if (stock == null) {
      if (_goods() case final goods?) await otherwise(goods);
      return;
    }
    final sold = [
      for (final l in _stockLines(workspaceId, made.source, made.sourceId))
        if (lines.containsKey(l.lineId)) l,
    ];
    final took = await stock.take(made.id, sold, lines, extras: extras, today: _today, causes: causes);
    final left = _left[made.sourceId] ??= {};
    for (final MapEntry(:key, :value) in took.entries) {
      (left[key] ??= []).addAll(value);
    }
  }

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async {
    final (today, since) = (_today, _sinceOf(workspaceId, source, sourceId));
    final delivered = _left[sourceId] ?? const <String, List<DeliveredGoods>>{};
    final lines = _stockLines(workspaceId, source, sourceId);
    final read = await store?.facts(lines, today: today, since: since, delivered: delivered);
    return DeliveryFacts(
      today: today,
      since: since,
      salePlace: read?.salePlace,
      places: read?.places ?? const [],
      lines: read?.lines ?? const {},
      delivered: read?.delivered ?? const {},
      credited: creditedAhead(source == GoodsDeliverySource.order ? invoiceOf(sourceId) : sourceId),
      unitCodes: _unitCodesAsked(workspaceId, source, sourceId),
      deliveredUnitCodes: _unitCodes.of(sourceId),
    );
  }

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {
    final at = _made.indexOfId(deliveryId);
    if (at < 0) throw _refused(DkCode.dkj09);
    if (carriage.carrier.length > DeliveryCarriage.carrierMaxLength ||
        carriage.trackingCode.length > DeliveryCarriage.trackingCodeMaxLength) {
      throw _refused(DkCode.dkj08);
    }
    final (:sourceId, :delivery) = _made[at];
    final was = delivery.carriage;
    // as the server: the same said again changes nothing
    if (was.carrier == carriage.carrier && was.trackingCode == carriage.trackingCode) return;
    _made[at] = (
      sourceId: sourceId,
      delivery: GoodsDelivery(
        id: delivery.id,
        deliveredAt: delivery.deliveredAt,
        deliveredOn: delivery.deliveredOn,
        lines: delivery.lines,
        handover: delivery.handover,
        carriage: carriage,
      ),
    );
    if (destinations(workspaceId, sourceId) != null) onTracked(sourceId, delivery.id);
    await onShipped?.call();
  }

  /// The line's number on [invoice], counted from 1.
  static int _lineNumber(Invoice invoice, String lineId) {
    for (final (i, l) in invoice.lines.indexed) {
      if (l.commercial case CommercialLineV1(lineId: final id) when id == lineId) return i + 1;
    }
    return 0;
  }

  static PostgrestException _refused(String code) => demoDeliveryRefused(code);
}

final _deliveries = Expando<DemoGoodsDelivery>('demo goods deliveries');

/// The deliveries of one Demo business's money: one book for the session, whichever screen reads it.
DemoGoodsDelivery demoGoodsDeliveryOf(DemoMoney money, DemoInvoiceGoods? Function() goods, DateTime Function() now) =>
    _deliveries[money] ??= DemoGoodsDelivery(money, goods, now);

/// The deliveries of [money]'s business; null while nothing asked for them, so that it is their store who makes the book.
DemoGoodsDelivery? demoGoodsDeliveryMade(DemoMoney money) => _deliveries[money];

/// The business's invoice commands selling from [goods]; [onDelivery] says whether goods leave on deliveries of their
/// own, and the credit of such an invoice is bounded by what its deliveries took out.
DemoStandaloneInvoiceCommands demoDeliveringCommands(
  DemoMoney money,
  DemoInvoiceGoods goods,
  bool Function() onDelivery, [
  DemoNamedTerms? namedTerms,
]) => money.standaloneInvoiceCommands
  ..goods = goods
  ..goodsOnDelivery = onDelivery
  ..namedTerms = namedTerms
  ..deliveredOf = demoGoodsDeliveryOf(money, () => goods, money.clock).deliveredOf;

/// Whether an invoice takes the goods out itself: only while deliveries of their own are not [on].
bool Function() demoGoodsLeaveWithInvoice({required bool on}) => () => !on;

/// The deliveries port of the open business: its money and the goods ledger it sells from.
Override demoGoodsDeliveryPort(DemoMoney Function(Ref ref) money, DemoInvoiceGoods Function(Ref ref) goods) =>
    goodsDeliveryPortProvider.overrideWith((ref) {
      final (m, g) = (money(ref), goods(ref));
      return demoGoodsDeliveryOf(m, () => g, m.clock);
    });
