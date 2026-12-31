// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The orders two linked businesses share, kept in memory by the server's rules: one answer per version, an older version
// is refused, the same acceptance asked twice makes one document, a line becomes an item once.
import 'dart:async' show FutureOr;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import '../../codes/dk_code.dart';
import '../../trace/trace_logger.dart';
import 'demo_orders_domain.dart';
import 'fake_counterpart_changes.dart';
import 'fake_counterpart_rows.dart';

export 'demo_orders_domain.dart';
export 'fake_counterpart_changes.dart' show SharedOrderDocuments, SharedOrderShipments;
export 'fake_counterpart_rows.dart' show SharedOrderRow;

/// The businesses the customer or supplier of a document is linked with, the terms its sent revision shares, and which of
/// its lines are services.
typedef SharedDocument = ({Set<String> partners, int revision, CounterpartTerms terms, Set<String> services});

/// A link of a business as the setting asks for it: the other business, the side the open one has on it, and whether it
/// is confirmed.
typedef OwnLink = ({String partnerId, CounterpartSide side, bool confirmed});

/// The shared orders of the Demo and of the tests.
class FakeCounterpartRepository implements CounterpartRepository {
  /// [names] gives a business its name. [documentOf] reads a sent document for its proposal, null when it
  /// cannot be shared. [make] makes the document of the business that accepts; [makeItem] makes an item of
  /// a line. [mayRead] says whether the open person reads a side of a business, [mayAdd] whether they add items there.
  /// [stands] says whether two businesses are still linked. [documents] reads and writes the documents of both sides;
  /// without it an order says nothing of how they stand and takes no change. [shipments] tells the buyer what the seller
  /// ships; without it no order says anything of that.
  FakeCounterpartRepository({
    required this.names,
    required this.clock,
    required this.make,
    this.documentOf,
    this.makeItem,
    this.nameInOrder,
    this.mayRead,
    this.mayAdd,
    this.stands,
    this.linkOf,
    this.me,
    this.memberId,
    this.mayTakeOver,
    this.documents,
    this.shipments,
    this.onLinked,
    this.startLimit = const LinkAutoLimit(),
    Set<String> noticed = const {},
  }) : _noticed = {...noticed};

  /// The limit of a link nobody has set one at, so that the Demo's pair has one from the start.
  final LinkAutoLimit startLimit;

  final String Function(String workspaceId) names;
  final DateTime Function() clock;
  final Future<MadeCounterpart> Function(String workspaceId, Counterpart proposal, String requestId) make;
  final FutureOr<SharedDocument?> Function(String workspaceId, CounterpartKind kind, String documentId)? documentOf;
  final Future<String> Function(String workspaceId, Counterpart proposal, CounterpartLine line)? makeItem;

  /// Names the item in the line of the draft order it came from; what became of that line.
  final Future<AddedOrderLine> Function(String workspaceId, String orderId, CounterpartLine line, String itemId)?
  nameInOrder;
  final FutureOr<bool> Function(String workspaceId, CounterpartSide side)? mayRead;
  final FutureOr<bool> Function(String workspaceId)? mayAdd;
  final Future<bool> Function(({String seller, String buyer}) pair)? stands;

  /// Reads a link of a business's own by its id; null when it has none such.
  final FutureOr<OwnLink?> Function(String workspaceId, String linkId)? linkOf;

  /// The name of the open person, who switches a setting on in their own name.
  final FutureOr<String> Function(String workspaceId)? me;

  /// The member the open person is in a business.
  final FutureOr<String?> Function(String workspaceId)? memberId;

  /// Whether a side of a business takes over by itself in the name of [memberId]: the shared orders are on there, and that
  /// member still holds the right. Who sends plays no part in it.
  final FutureOr<bool> Function(String workspaceId, CounterpartSide side, String? memberId)? mayTakeOver;
  final SharedOrderDocuments? documents;
  final SharedOrderShipments? shipments;

  /// Told when an order is joined, so that its two documents say from then on when they change.
  final void Function(SharedOrderRow row)? onLinked;

  /// What the two sides change on the orders they both have; null without [documents].
  late final FakeCounterpartChanges? _changes = switch (documents) {
    null => null,
    final own => FakeCounterpartChanges(documents: own, clock: clock, takesOver: _takesOver),
  };

  final List<SharedOrderRow> _rows = [];

  /// What takes over by itself, by the link it is switched on at, with the business and the link it belongs to.
  final Map<String, ({String workspaceId, OwnLink link, LinkAutoAccept setting, String? memberId})> _auto = {};

  /// The limit of each link that has one; it outlasts the switch.
  final Map<String, LinkAutoLimit> _limits = {};

  /// The links switched on before there was a limit whose notice nobody confirmed.
  final Set<String> _noticed;

  /// The requests that were answered yes, in order; a test counts them.
  final List<String> accepted = [];

  /// Puts a proposal of [documentId] between two businesses, as its sender proposed it; its id.
  String seed({
    required ({String seller, String buyer}) between,
    required CounterpartKind kind,
    required String documentId,
    required CounterpartTerms terms,
    int revision = 1,
    Set<String> services = const {},
  }) {
    // the proposal to another business ends with what it read
    for (final other in _rows.where((r) => r.isOf(kind, documentId) && !r.isBetween(between))) {
      other.state = CounterpartState.ended;
    }
    final row = _rows.where((r) => r.isOf(kind, documentId) && r.isBetween(between)).firstOrNull;
    final version = CounterpartVersion(
      version: (row?.versions.length ?? 0) + 1,
      terms: terms,
      proposedAt: clock(),
      change: _change(row?.versions.last.terms, terms),
    );
    if (row != null) {
      row
        ..versions.add(version)
        ..revision = revision
        ..state = CounterpartState.proposed;
      return row.id;
    }
    final made = SharedOrderRow('counterpart-${_rows.length + 1}', between.seller, between.buyer, kind, services)
      ..documents[kind] = documentId
      ..revision = revision
      ..versions.add(version);
    _rows.add(made);
    return made.id;
  }

  /// Puts an order both businesses have a document of, as the buyer [between] names sent it: the seller's is [saleId], whose
  /// lines belong to the buyer's by [matches].
  SharedOrderRow seedJoined({
    required ({String seller, String buyer}) between,
    required String purchaseId,
    required String saleId,
    required CounterpartTerms terms,
    required Map<String, String> matches,
  }) {
    final id = seed(between: between, kind: CounterpartKind.purchaseOrder, documentId: purchaseId, terms: terms);
    final row = _rows.firstWhere((r) => r.id == id)
      ..documents[CounterpartKind.salesOrder] = saleId
      ..state = CounterpartState.linked
      ..matches = matches;
    onLinked?.call(row);
    shipments?.tell(row);
    return row;
  }

  /// Puts what [side] of [row] changed, as its [revision] states it in [terms]. It waits for the other side, which has
  /// [refused] it where a reason and a day are given: the two differ then.
  void seedChange(
    SharedOrderRow row,
    CounterpartSide side,
    CounterpartTerms terms, {
    required int revision,
    ({String reason, DateTime at})? refused,
  }) {
    final changes = _changes!;
    final change = changes.say(
      row,
      side,
      CounterpartAskKind.revise,
      terms: terms,
      from: (requestId: null, revision: revision),
    );
    if (refused == null) {
      row.syncState = changes.asks(change);
      return;
    }
    change
      ..answerReason = refused.reason
      ..close(SharedOrderChangeState.refused, refused.at);
    row
      ..syncState = CounterpartSyncState.diverged
      ..syncReason = CounterpartSyncReason.terms;
  }

  /// The business that proposed [id], and its document.
  ({String businessId, String documentId}) senderOf(String id) {
    final row = _rows.firstWhere((r) => r.id == id);
    return (businessId: row.sender, documentId: row.documents[row.origin]!);
  }

  /// Ends the link of [id]: what was proposed cannot be answered any more, documents stay.
  void end(String id) => _rows.firstWhere((r) => r.id == id).state = CounterpartState.ended;

  /// Something of the shared orders of [workspaceId] moved that the buyer is told of without being asked: the business
  /// delivered, said a day or a carrier, took goods back, sent its order, or switched the shared orders on.
  Future<void> shipped(String workspaceId) async {
    await _endUnlinked();
    for (final row in _rows.toList()) {
      if (row.sideOf(workspaceId) != null) await _tell(row);
    }
  }

  /// The linked order whose document of [kind] is [documentId]; null when there is none.
  SharedOrderRow? _linkedOf(CounterpartKind kind, String documentId) => _rows
      .where((r) => r.state == CounterpartState.linked && r.documents[kind] == documentId)
      .firstOrNull;

  /// The shared order that came from the quote [quoteId] and was accepted, also after the link ended; null without one.
  SharedOrderRow? fromQuote(String quoteId) => _rows
      .where((r) => r.origin == CounterpartKind.quote && r.documents[CounterpartKind.quote] == quoteId)
      .where((r) => r.documents.containsKey(CounterpartKind.purchaseOrder))
      .firstOrNull;

  /// Whether the supplier of the purchase order [purchaseId] says itself which refused goods it sends again.
  Future<bool> supplierSays(String purchaseId) async => switch (_linkedOf(CounterpartKind.purchaseOrder, purchaseId)) {
    final row? => await _changes?.tells(row) ?? false,
    null => false,
  };

  /// The buyer booked goods of the [lines] of its order [purchaseId]: what went back to the seller is counted again.
  Future<void> arrived(String purchaseId, Iterable<int> lines) async {
    final row = _linkedOf(CounterpartKind.purchaseOrder, purchaseId);
    if (row == null) return;
    for (final line in lines) {
      row.toldAtBooking[line] = row.told.length;
    }
    await _tell(row);
  }

  /// What the linked buyer of the sales order [saleId] was told of its line [lineId], and what it accepted.
  ({ExactQuantity sent, ExactQuantity accepted})? buyerAccepted(String saleId, String lineId) =>
      switch (_linkedOf(CounterpartKind.salesOrder, saleId)) {
        final row? => shipments?.accepted(row, lineId),
        null => null,
      };

  /// Whether the linked buyer of the sales order [saleId] has its own complete or closed.
  Future<bool> buyerDone(String saleId) async => switch (_linkedOf(CounterpartKind.salesOrder, saleId)) {
    final row? => (await _changes?.tells(row) ?? false) && (shipments?.buyerDone(row) ?? false),
    null => false,
  };

  /// Tells the buyer of [row] what the seller ships, while the order is joined and both have the shared orders on.
  Future<void> _tell(SharedOrderRow row) async {
    if (await _changes?.tells(row) ?? false) shipments?.tell(row);
  }

  @override
  Future<List<Counterpart>?> of(String workspaceId) async {
    await _endUnlinked();
    final adds = await _adds(workspaceId);
    return [
      for (final r in [..._rows.reversed])
        for (final side in CounterpartSide.values)
          if (r.businessOf(side) == workspaceId && (await mayRead?.call(workspaceId, side) ?? true))
            await _seen(r, side, adds: adds),
    ];
  }

  /// Whether the open person makes items of lines in [workspaceId].
  Future<bool> _adds(String workspaceId) async => makeItem != null && (await mayAdd?.call(workspaceId) ?? true);

  /// Ends what stands between businesses whose link has ended.
  Future<void> _endUnlinked() async {
    for (final r in [..._rows]) {
      final linked = await stands?.call((seller: r.seller, buyer: r.buyer)) ?? true;
      if (!linked) r.state = CounterpartState.ended;
    }
  }

  /// The row [r] as the business on [side] reads it; [adds]: its person makes items.
  Future<Counterpart> _seen(SharedOrderRow r, CounterpartSide side, {required bool adds}) async {
    // both sides have, or had, their document once it was accepted
    final sync = r.documents.length > 1 ? await _changes?.seen(r, side) : null;
    final received = (side == CounterpartSide.seller) == (r.origin == CounterpartKind.purchaseOrder);
    final now = r.versions.last;
    final partnerId = r.businessOf(side == CounterpartSide.seller ? CounterpartSide.buyer : CounterpartSide.seller);
    final open = r.state == CounterpartState.proposed || r.state == CounterpartState.linked;
    return Counterpart(
      id: r.id,
      side: side,
      partnerId: received ? null : partnerId,
      partner: names(partnerId),
      origin: r.origin,
      received: received,
      state: r.state,
      version: now.version,
      revision: r.revision,
      terms: now.terms,
      proposedAt: now.proposedAt,
      accepted: r.documents.length > 1,
      automatic: received && r.automatic,
      canAnswer: received && r.state == CounterpartState.proposed,
      canAddItems: received && side == CounterpartSide.buyer && open && adds,
      reason: now.reason,
      documents: {
        for (final MapEntry(:key, :value) in r.documents.entries)
          if ((key == CounterpartKind.purchaseOrder) == (side == CounterpartSide.buyer)) key: value,
      },
      versions: [...r.versions],
      sync: sync,
      shipment: side == CounterpartSide.buyer && r.documents.length > 1 ? shipments?.read(r) : null,
      items: {
        if (received)
          for (final l in now.terms.lines)
            l.id: switch (r.items[l.id]) {
              final item? => (state: CounterpartLineItem.mapped, itemId: item),
              null when r.services.contains(l.id) => (state: CounterpartLineItem.service, itemId: null),
              null => (state: CounterpartLineItem.unmapped, itemId: null),
            },
      },
    );
  }

  @override
  Future<void> propose(
    String workspaceId,
    CounterpartKind kind,
    String documentId, {
    required String partnerId,
    required int revision,
    required String requestId,
  }) async {
    await _endUnlinked();
    final document = await documentOf?.call(workspaceId, kind, documentId);
    if (document == null || !document.partners.contains(partnerId)) throw _refused(DkCode.dkq22, 'no_link');
    if (document.revision != revision) throw _refused(DkCode.dkq20, 'stale');
    final buys = kind == CounterpartKind.purchaseOrder;
    final between = (seller: buys ? partnerId : workspaceId, buyer: buys ? workspaceId : partnerId);
    final rows = _rows.where((r) => r.isOf(kind, documentId));
    final joined = _rows
        .where((r) => r.state == CounterpartState.linked && r.documents[kind] == documentId)
        .firstOrNull;
    if (joined != null) {
      // a quote was answered as it was read; an order says what it states now
      final sent =
          kind != CounterpartKind.quote &&
          joined.isBetween(between) &&
          (await _changes?.sentAgain(joined, joined.sideOf(workspaceId)!, revision) ?? false);
      if (sent) return _tell(joined);
      throw _refused(DkCode.dkq20, 'answered');
    }
    final row = rows.where((r) => r.isBetween(between)).firstOrNull;
    if (row != null && row.state == CounterpartState.proposed && row.revision == revision) return;
    final id = seed(
      between: between,
      kind: kind,
      documentId: documentId,
      terms: document.terms,
      revision: revision,
      services: document.services,
    );
    if (kind != CounterpartKind.quote) await _takeOver(_rows.firstWhere((r) => r.id == id));
  }

  /// Accepts [row] by itself where the business that received it has that switched on. What is refused waits for a person,
  /// and the business that sent it hears nothing of it. A quote never comes here: accepting it places an order.
  Future<void> _takeOver(SharedOrderRow row) async {
    if (await _takesOver(row, row.receiver) == null) return;
    try {
      final seen = await _seen(row, row.receiver, adds: false);
      await _accept(row, seen, version: seen.version, requestId: '${row.id}:auto');
      row.automatic = true;
    } on Exception catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'demo', 'linked order waits for a person', error: e, stackTrace: st);
    }
  }

  /// Whether [side] of [row] takes over by itself what comes in: it is switched on at its own link to the other business,
  /// and whoever switched it on still stands for it there.
  Future<LinkAutoAccept?> _takesOver(SharedOrderRow row, CounterpartSide side) async {
    final mine = row.businessOf(side), theirs = row.businessOf(otherSide(side));
    for (final MapEntry(key: linkId, value: set) in _auto.entries.toList()) {
      if (set.workspaceId != mine || set.link.side != side || set.link.partnerId != theirs) continue;
      // the setting ends with its link: a later link of the same two starts with it off
      if (!((await linkOf?.call(mine, linkId))?.confirmed ?? false)) continue;
      if (await mayTakeOver?.call(mine, side, set.memberId) ?? true) return autoAcceptOf(linkId);
    }
    return null;
  }

  @override
  Future<LinkAutoAccept?> setAutoAccept(
    String workspaceId,
    String linkId, {
    required bool on,
    required String requestId,
  }) async {
    final link = await linkOf?.call(workspaceId, linkId);
    if (link == null) throw _refused(DkCode.dkq01, null);
    if (!on) {
      _auto.remove(linkId);
      return null;
    }
    if (!link.confirmed) throw _refused(DkCode.dkq22, 'no_link');
    if (_auto[linkId] case final had?) {
      // it stays with whoever switched it on, unless they no longer stand for it
      if (await mayTakeOver?.call(workspaceId, link.side, had.memberId) ?? true) return autoAcceptOf(linkId);
    }
    final setting = LinkAutoAccept(since: clock(), by: await me?.call(workspaceId) ?? '');
    _auto[linkId] = (
      workspaceId: workspaceId,
      link: link,
      setting: setting,
      memberId: await memberId?.call(workspaceId),
    );
    return autoAcceptOf(linkId);
  }

  @override
  Future<void> setAutoLimit(String workspaceId, String linkId, LinkAutoLimit limit, {required String requestId}) async {
    if (!((await linkOf?.call(workspaceId, linkId))?.confirmed ?? false)) throw _refused(DkCode.dkq22, 'no_link');
    _limits[linkId] = limit;
    _noticed.remove(linkId);
  }

  @override
  Future<void> confirmAutoLimit(String workspaceId, String linkId, {required String requestId}) async {
    _noticed.remove(linkId);
  }

  /// The joined order [workspaceId] writes its side of, found by [test], with that side and what changes it.
  Future<(SharedOrderRow, CounterpartSide, FakeCounterpartChanges)> _own(
    String workspaceId,
    bool Function(SharedOrderRow row) test,
  ) async {
    await _endUnlinked();
    final row = _rows.where((r) => r.sideOf(workspaceId) != null && test(r)).firstOrNull;
    final changes = _changes;
    if (row == null || changes == null) throw _refused(DkCode.dkq01, null);
    final side = row.sideOf(workspaceId)!;
    await _mayWrite(workspaceId, side);
    return (row, side, changes);
  }

  /// Refuses the open person who does not write the orders of [side] at [workspaceId], and a business without the function.
  Future<void> _mayWrite(String workspaceId, CounterpartSide side) async {
    if (await mayRead?.call(workspaceId, side) ?? true) return;
    throw _refused(await documents?.runs(workspaceId) ?? true ? DkCode.dkn01 : DkCode.dkg01, null);
  }

  /// The order the change [ask] is asked on, and the change, for the side that answers it.
  Future<(SharedOrderRow, SharedOrderChange, FakeCounterpartChanges)> _asked(
    String workspaceId,
    CounterpartAsk ask,
  ) async {
    final (row, _, changes) = await _own(
      workspaceId,
      (r) => r.changes.any((c) => c.id == ask.id && c.side != r.sideOf(workspaceId)),
    );
    return (row, changes.asked(row, ask), changes);
  }

  @override
  Future<void> acceptChange(String workspaceId, CounterpartAsk ask, {required String requestId}) async {
    final (row, change, changes) = await _asked(workspaceId, ask);
    await changes.accept(row, change, requestId);
    await _tell(row);
  }

  @override
  Future<void> refuseChange(
    String workspaceId,
    CounterpartAsk ask, {
    required String reason,
    required String requestId,
  }) async {
    final (row, change, changes) = await _asked(workspaceId, ask);
    await changes.refuse(row, change, reason, requestId);
  }

  @override
  Future<void> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  }) async {
    final (row, side, changes) = await _own(workspaceId, (r) => r.id == id);
    if (side != CounterpartSide.buyer) throw _refused(DkCode.dkq01, null);
    await changes.wish(row, revision: revision, lines: lines, wantedOn: wantedOn, requestId: requestId);
  }

  @override
  Future<void> takeTheirs(
    String workspaceId,
    String id, {
    required String digest,
    required String requestId,
  }) async {
    final (row, side, changes) = await _own(workspaceId, (r) => r.id == id);
    await changes.takeTheirs(row, side, digest, requestId);
    await _tell(row);
  }

  @override
  Future<void> sendMine(String workspaceId, String id, {required String requestId}) async {
    final (row, side, changes) = await _own(workspaceId, (r) => r.id == id);
    await changes.sendMine(row, side, requestId);
    await _tell(row);
  }

  /// The document [documentId] of [kind] was confirmed, closed or cancelled at [workspaceId], with a [reason]: the other
  /// business hears of it when it shares the order.
  Future<void> changed(String workspaceId, CounterpartKind kind, String documentId, String reason) async {
    await _endUnlinked();
    for (final row in _rows.toList()) {
      final sells = kind == CounterpartKind.salesOrder;
      if (row.businessOf(sells ? CounterpartSide.seller : CounterpartSide.buyer) != workspaceId) continue;
      // reading the document of a side finds the order that was made from the accepted quote
      if (sells) await documents?.stated(row, CounterpartSide.seller);
      if (row.documents[kind] != documentId) continue;
      await (sells ? _changes?.saleChanged(row, reason) : _changes?.purchaseChanged(row, reason));
      await _tell(row);
    }
  }

  /// The setting of a link, for the list of a business's own links; null when it is off.
  LinkAutoAccept? autoAcceptOf(String linkId) => switch (_auto[linkId]?.setting) {
    final set? when _noticed.contains(linkId) || !identical(_limits[linkId] ?? startLimit, set.limit) => LinkAutoAccept(
      since: set.since,
      by: set.by,
      limit: _limits[linkId] ?? startLimit,
      notice: _noticed.contains(linkId),
    ),
    final set => set,
  };

  @override
  Future<MadeCounterpart> accept(
    String workspaceId,
    String id, {
    required int version,
    required String requestId,
  }) async {
    final (row, seen) = await _received(workspaceId, id);
    await _mayWrite(workspaceId, row.receiver);
    return _accept(row, seen, version: version, requestId: requestId);
  }

  /// Accepts [version] of [row], as its receiver reads it in [seen], for a person or by itself: whoever calls it has asked
  /// for the right.
  Future<MadeCounterpart> _accept(
    SharedOrderRow row,
    Counterpart seen, {
    required int version,
    required String requestId,
  }) async {
    final bought = row.origin == CounterpartKind.purchaseOrder;
    final kind = bought ? CounterpartKind.salesOrder : CounterpartKind.purchaseOrder;
    if (row.state == CounterpartState.linked && seen.version == version) {
      return (kind: kind, documentId: row.documents[kind]!);
    }
    _judge(row, seen, version);
    // a document its sender changed or withdrew since is not the one that was read
    final document = await documentOf?.call(row.sender, row.origin, row.documents[row.origin]!);
    if (documentOf != null && document?.revision != row.revision) throw _refused(DkCode.dkq20, 'stale');
    final made = await make(row.businessOf(row.receiver), seen, requestId);
    accepted.add(requestId);
    row.documents[made.kind] = made.documentId;
    await _join(row);
    return made;
  }

  /// Joins [row], both of whose documents are there: its lines belong together by their place, as accepting wrote them.
  Future<void> _join(SharedOrderRow row) async {
    row
      ..state = CounterpartState.linked
      ..matches = {
        for (final (i, l) in row.versions.last.terms.lines.indexed)
          l.id: row.origin == CounterpartKind.purchaseOrder ? l.id : '${i + 1}',
      };
    onLinked?.call(row);
    await _changes?.settle(row);
    await _tell(row);
  }

  @override
  Future<void> refuse(
    String workspaceId,
    String id, {
    required int version,
    required String reason,
    required String requestId,
  }) async {
    final (row, seen) = await _received(workspaceId, id);
    if (row.state == CounterpartState.refused && row.answered == requestId) return;
    _judge(row, seen, version);
    final last = row.versions.removeLast();
    row
      ..versions.add(
        CounterpartVersion(
          version: last.version,
          terms: last.terms,
          proposedAt: last.proposedAt,
          reason: reason,
          change: last.change,
        ),
      )
      ..answered = requestId
      ..state = CounterpartState.refused;
  }

  @override
  Future<AddedItem> addItem(
    String workspaceId,
    String id,
    String lineId, {
    required int version,
    required String requestId,
  }) async {
    final (row, seen) = await _received(workspaceId, id);
    if (seen.version != version) throw _refused(DkCode.dkq20, 'stale');
    if (!seen.canAddItems) throw _refused(DkCode.dkq20, 'answered');
    if (row.services.contains(lineId)) throw _refused(DkCode.dkq21, 'service');
    final line = seen.terms.lines.firstWhere((l) => l.id == lineId);
    final item = row.items[lineId] ??= await makeItem!(workspaceId, seen, line);
    final order = row.documents[CounterpartKind.purchaseOrder];
    return (
      itemId: item,
      nextOrderFindsIt: line.articleCode.isNotEmpty,
      orderLine: switch (order) {
        null => AddedOrderLine.named,
        // an order made from a quote is sent at once
        _ when row.origin == CounterpartKind.quote => AddedOrderLine.asSent,
        final id => await nameInOrder?.call(workspaceId, id, line, item) ?? AddedOrderLine.changed,
      },
    );
  }

  /// The proposal [id] that [workspaceId] received, as it is kept and as it is read.
  Future<(SharedOrderRow, Counterpart)> _received(String workspaceId, String id) async {
    await _endUnlinked();
    final adds = await _adds(workspaceId);
    for (final r in _rows.where((r) => r.id == id)) {
      final side = r.origin == CounterpartKind.purchaseOrder ? CounterpartSide.seller : CounterpartSide.buyer;
      if (r.businessOf(side) == workspaceId) return (r, await _seen(r, side, adds: adds));
    }
    throw _refused(DkCode.dkq01, null);
  }

  /// Refuses an answer to what was answered, ended or changed.
  void _judge(SharedOrderRow row, Counterpart seen, int version) {
    if (row.state == CounterpartState.ended) throw _refused(DkCode.dkq22, 'no_link');
    if (seen.version != version) throw _refused(DkCode.dkq20, 'stale');
    if (row.state != CounterpartState.proposed) throw _refused(DkCode.dkq20, 'answered');
  }

  /// What [now] changed against [before], as the server says it; null for a first version.
  CounterpartChange? _change(CounterpartTerms? before, CounterpartTerms now) {
    if (before == null) return null;
    final old = {for (final l in before.lines) l.id: _said(l)};
    final ids = {for (final l in now.lines) l.id};
    return (
      netCentsBefore: before.netCents,
      dates: before.validUntil != now.validUntil || before.wantedOn != now.wantedOn,
      added: [
        for (final l in now.lines)
          if (!old.containsKey(l.id)) l.id,
      ],
      removed: [
        for (final id in old.keys)
          if (!ids.contains(id)) id,
      ],
      changed: [
        for (final l in now.lines)
          if (old[l.id] case final was? when was != _said(l)) l.id,
      ],
    );
  }

  /// A refusal as the server words it.
  Exception _refused(String code, String? detail) => counterpartRefusal(code, detail);
}

/// Everything a line says, to tell two versions of it apart.
Object _said(CounterpartLine l) => (l.description, l.quantity, l.unit, l.unitPriceCents, l.priceWithVat, l.articleCode);
