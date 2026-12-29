// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The orders with businesses on other servers, from memory, for the Demo and the tests. It answers and refuses as the server's
// functions do; the documents themselves belong to other repositories, which hear of each step through the hooks.
import '../../codes/dk_code.dart';
import '../demo_table.dart';
import '../routing/demo_routing_features.dart';
import 'purchases/demo_purchase_rules.dart' show demoRefused;

/// What a line can become: an item by its name, and whether it has variants of which one must be named.
typedef RemoteItemHere = ({String name, Map<String, String> variants});

/// [RemoteOrderRepository] in memory.
class FakeRemoteOrders implements RemoteOrderRepository {
  FakeRemoteOrders({required this.now, List<RemoteOrder> orders = const [], this.seededFor})
    : orders = DemoTable((o) => o.id, orders);

  final DateTime Function() now;

  /// Newest first, as the server lists them.
  final DemoTable<RemoteOrder> orders;

  /// The business the orders belong to; without it every business reads them.
  final String? seededFor;

  /// The next call is refused with this and changes nothing.
  Object? refuseNext;

  /// The next write is done, and its answer gets lost.
  Object? loseNext;

  /// The request ids that arrived, in their order.
  final List<String> requests = [];

  /// Sends the purchase order and answers what the supplier reads of it; unset, an order without lines.
  Future<({String partyId, String business, List<RemoteOrderLine> lines})> Function(String purchaseOrderId)? onSend;

  /// Makes a taken back purchase order a draft again.
  Future<void> Function(String purchaseOrderId)? onBack;

  /// The item [itemId] of the supplier; unset, every item is there and has no variants.
  Future<RemoteItemHere?> Function(String itemId)? itemHere;

  /// Writes the item and its variant into the line of the supplier's draft, or takes them out for a line sold as written.
  Future<void> Function(String salesOrderId, String lineId, String? itemId, String? variantId)? onChosen;

  /// Whether the supplier's draft still says what was asked; unset, it does.
  Future<bool> Function(String salesOrderId)? draftSame;

  /// Confirms the supplier's sales order, or lets its draft go.
  Future<void> Function(String salesOrderId)? onConfirmed, onDeclined;

  final Set<String> _done = {};

  @override
  Future<List<RemoteOrder>> of(String workspaceId, {String? documentId}) async => [
    if (seededFor == null || seededFor == workspaceId)
      for (final o in orders)
        if (documentId == null || o.documentId == documentId) o,
  ];

  @override
  Future<List<RemoteOrder>> ofDocuments(String workspaceId, List<String> documentIds) async => [
    for (final o in await of(workspaceId))
      if (documentIds.contains(o.documentId)) o,
  ];

  /// Refuses once when [refuseNext] says so.
  void _check() {
    final refusal = refuseNext;
    refuseNext = null;
    if (refusal != null) Error.throwWithStackTrace(refusal, StackTrace.current);
  }

  /// Loses the answer once when [loseNext] says so.
  void _answered() {
    final lost = loseNext;
    loseNext = null;
    if (lost != null) Error.throwWithStackTrace(lost, StackTrace.current);
  }

  /// The round of [documentId] that counts; refuses when there is none.
  RemoteOrder _mine(String documentId) =>
      remoteOrderOf(orders, documentId) ?? _unknown();

  /// Refuses an order this server does not know.
  Never _unknown() => throw demoRefused(DkCode.dku04, 'unknown order with a business on another server');

  /// As [_mine], and refuses an order that was answered.
  RemoteOrder _toAnswer(String salesOrderId) {
    final o = _mine(salesOrderId);
    if (o.state != RemoteOrderState.open) {
      throw demoRefused(DkCode.dkr22, 'answered or taken back', {'state': o.state.name});
    }
    return o;
  }

  /// Puts [o] in the place of the order it was.
  void _put(RemoteOrder o) => orders.upsert(o);

  /// [o] in another state, with what else changed.
  RemoteOrder _with(
    RemoteOrder o,
    RemoteOrderState state, {
    List<RemoteOrderLine>? lines,
    String? declinedBecause,
    bool gone = false,
    bool seen = false,
  }) => RemoteOrder(
    id: o.id,
    side: o.side,
    state: state,
    sentAt: o.sentAt,
    documentId: gone ? null : o.documentId,
    partyId: o.partyId,
    business: o.business,
    fingerprint: o.fingerprint,
    reason: state == RemoteOrderState.check ? o.reason : null,
    declinedBecause: declinedBecause ?? o.declinedBecause,
    lines: lines ?? o.lines,
    actedAt: state == o.state ? o.actedAt : now(),
    seen: seen || o.seen,
    partnerMoved: o.partnerMoved,
  );

  @override
  Future<void> send(String purchaseOrderId, String requestId) async {
    requests.add(requestId);
    _check();
    if (!_done.contains(requestId)) {
      final round = remoteOrderOf(orders, purchaseOrderId);
      if (round != null && !round.canSendAgain) {
        throw demoRefused(DkCode.dkr19, 'this order is under way', {'state': round.state.name});
      }
      final sent = await onSend?.call(purchaseOrderId);
      _done.add(requestId);
      if (round != null && round.waitsForUs) _put(_with(round, round.state, seen: true));
      orders.insert(
        0,
        RemoteOrder(
          id: 'remote-order-${orders.length + 1}',
          side: RemoteSide.buyer,
          state: RemoteOrderState.sending,
          sentAt: now(),
          documentId: purchaseOrderId,
          partyId: sent?.partyId ?? '',
          business: sent?.business ?? '',
          fingerprint: 'terms-${orders.length + 1}',
          lines: sent?.lines ?? const [],
        ),
      );
    }
    _answered();
  }

  @override
  Future<void> withdraw(String purchaseOrderId) async {
    _check();
    final o = _mine(purchaseOrderId);
    if (o.state != RemoteOrderState.withdrawing && o.state != RemoteOrderState.withdrawn) {
      if (!o.canTakeBack) throw demoRefused(DkCode.dkr22, 'cannot be taken back any more', {'state': o.state.name});
      // what never left is back at once; what arrived has to be asked back
      final back = o.state == RemoteOrderState.sending;
      _put(_with(o, back ? RemoteOrderState.withdrawn : RemoteOrderState.withdrawing));
      if (back) await onBack?.call(purchaseOrderId);
    }
    _answered();
  }

  @override
  Future<void> choose(String salesOrderId, String lineId, {String? itemId, String? variantId}) async {
    _check();
    final o = _toAnswer(salesOrderId);
    Never refuse(String problem) => throw demoRefused(DkCode.dkr23, 'this cannot be chosen', {'problem': problem});
    if (!o.lines.any((l) => l.id == lineId && l.doubts.isNotEmpty)) refuse('line');
    final item = switch (itemId) {
      null => null,
      final id => await (itemHere?.call(id) ?? Future.value((name: id, variants: const <String, String>{}))),
    };
    if (itemId != null && item == null) refuse('item');
    if (item != null && variantId == null && item.variants.isNotEmpty) refuse('variant_missing');
    if (variantId != null && !(item?.variants.containsKey(variantId) ?? false)) refuse('variant');
    await onChosen?.call(salesOrderId, lineId, itemId, variantId);
    _put(_with(o, o.state, lines: [
      for (final l in o.lines)
        if (l.id != lineId)
          l
        else
          RemoteOrderLine(
            id: l.id,
            description: l.description,
            articleCode: l.articleCode,
            doubts: l.doubts,
            choice: RemoteLineChoice(asWritten: item == null, name: item?.name, variant: item?.variants[variantId]),
          ),
    ]));
    _answered();
  }

  @override
  Future<void> confirm(String salesOrderId, String fingerprint, String requestId) async {
    requests.add(requestId);
    _check();
    final now = _mine(salesOrderId);
    if (now.state != RemoteOrderState.confirmed || now.fingerprint != fingerprint) {
      final o = _toAnswer(salesOrderId);
      if (o.fingerprint != fingerprint) throw demoRefused(DkCode.dkr21, 'other terms', {'problem': 'fingerprint'});
      if (o.openLines.isNotEmpty) {
        throw demoRefused(DkCode.dkr20, 'choose first', {'lines': [for (final l in o.openLines) l.id]});
      }
      if (!await (draftSame?.call(salesOrderId) ?? Future.value(true))) {
        throw demoRefused(DkCode.dkr21, 'the draft says something else', {'problem': 'draft'});
      }
      await onConfirmed?.call(salesOrderId);
      _put(_with(o, RemoteOrderState.confirmed));
    }
    _answered();
  }

  @override
  Future<void> decline(String salesOrderId, String reason, String requestId) async {
    requests.add(requestId);
    _check();
    if (!_done.contains(requestId)) {
      final o = _toAnswer(salesOrderId);
      final said = reason.trim();
      if (said.isEmpty || said.length > remoteDeclineMax) {
        throw demoRefused(DkCode.dku07, 'an order is declined with a reason');
      }
      await onDeclined?.call(salesOrderId);
      _done.add(requestId);
      _put(_with(o, RemoteOrderState.declined, declinedBecause: said, gone: true));
    }
    _answered();
  }

  @override
  Future<void> seen(String id) async {
    _check();
    final o = orders.byId(id);
    if (o == null) _unknown();
    if (o.state == RemoteOrderState.check) _put(_with(o, o.state, seen: true));
    _answered();
  }
}
